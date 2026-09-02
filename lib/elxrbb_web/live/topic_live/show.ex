defmodule ElxrBBWeb.TopicLive.Show do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        {@topic.title}
        <:subtitle>
          posted by {@topic.user.username} in
          <.link navigate={~p"/forums/#{@topic.forum}"} class="link link-hover">
            {@topic.forum.name}
          </.link>
          on {format_datetime(@topic.inserted_at)}
        </:subtitle>
        <:actions>
          <.button navigate={~p"/forums/#{@topic.forum}"}>
            <.icon name="hero-arrow-left" /> Back to forum
          </.button>
          <.button :if={@owns_topic?} navigate={~p"/topics/#{@topic}/edit"}>
            <.icon name="hero-pencil-square" /> Edit
          </.button>
          <.button
            :if={@owns_topic?}
            phx-click="delete_topic"
            data-confirm="Delete this topic and all of its replies?"
          >
            <.icon name="hero-trash" /> Delete
          </.button>
        </:actions>
      </.header>

      <article class="prose max-w-none whitespace-pre-wrap">{@topic.body}</article>

      <h2 class="mt-10 mb-2 text-lg font-semibold">
        {reply_heading(@replies_count)}
      </h2>

      <ul id="replies" phx-update="stream" class="divide-y divide-base-300">
        <li :for={{dom_id, reply} <- @streams.replies} id={dom_id} class="py-4">
          <div class="flex items-baseline justify-between gap-4">
            <p class="text-sm text-base-content/70">
              {reply.user.username} · {format_datetime(reply.inserted_at)}
            </p>
            <div :if={owns?(reply, @current_scope)} class="flex shrink-0 gap-3 text-sm">
              <.link navigate={~p"/replies/#{reply}/edit"} class="link link-hover">Edit</.link>
              <.link
                phx-click={JS.push("delete_reply", value: %{id: reply.id})}
                data-confirm="Delete this reply?"
                class="link link-hover"
              >
                Delete
              </.link>
            </div>
          </div>
          <p class="mt-1 whitespace-pre-wrap">{reply.body}</p>
        </li>
      </ul>

      <div :if={@current_scope} class="mt-8">
        <.form for={@reply_form} id="reply-form" phx-change="validate_reply" phx-submit="save_reply">
          <.input
            field={@reply_form[:body]}
            type="textarea"
            label="Post a reply"
            rows="5"
            required
          />
          <footer>
            <.button phx-disable-with="Posting..." variant="primary">Post reply</.button>
          </footer>
        </.form>
      </div>

      <p :if={is_nil(@current_scope)} class="mt-8 text-base-content/70">
        <.link navigate={~p"/users/log-in"} class="link link-primary">Log in</.link>
        to join the conversation.
      </p>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    topic = Forums.get_topic!(id)
    replies = Forums.list_replies(topic)

    {:ok,
     socket
     |> assign(:page_title, topic.title)
     |> assign(:topic, topic)
     |> assign(:owns_topic?, Forums.topic_owner?(topic, current_user(socket)))
     |> assign(:replies_count, length(replies))
     |> assign_reply_form()
     |> stream(:replies, replies)}
  end

  @impl true
  def handle_event("validate_reply", %{"reply" => reply_params}, socket) do
    changeset = Forums.change_reply(%ElxrBB.Forums.Reply{}, reply_params)
    {:noreply, assign(socket, reply_form: to_form(changeset, action: :validate))}
  end

  def handle_event("save_reply", %{"reply" => reply_params}, socket) do
    case Forums.create_reply(socket.assigns.topic, current_user(socket), reply_params) do
      {:ok, reply} ->
        {:noreply,
         socket
         |> update(:replies_count, &(&1 + 1))
         |> assign_reply_form()
         |> stream_insert(:replies, reply)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, reply_form: to_form(changeset))}
    end
  end

  def handle_event("delete_reply", %{"id" => id}, socket) do
    reply = Forums.get_reply!(id)

    if Forums.reply_owner?(reply, current_user(socket)) do
      {:ok, _} = Forums.delete_reply(reply)

      {:noreply,
       socket
       |> update(:replies_count, &(&1 - 1))
       |> stream_delete(:replies, reply)}
    else
      {:noreply, put_flash(socket, :error, "You can only delete your own replies.")}
    end
  end

  def handle_event("delete_topic", _params, socket) do
    topic = socket.assigns.topic

    if Forums.topic_owner?(topic, current_user(socket)) do
      {:ok, _} = Forums.delete_topic(topic)

      {:noreply,
       socket
       |> put_flash(:info, "Topic deleted successfully")
       |> push_navigate(to: ~p"/forums/#{topic.forum_id}")}
    else
      {:noreply, put_flash(socket, :error, "You can only delete your own topics.")}
    end
  end

  defp assign_reply_form(socket) do
    assign(socket, :reply_form, to_form(Forums.change_reply(%ElxrBB.Forums.Reply{})))
  end

  defp current_user(socket) do
    case socket.assigns.current_scope do
      %{user: user} -> user
      _ -> nil
    end
  end

  defp owns?(reply, %{user: user}), do: Forums.reply_owner?(reply, user)
  defp owns?(_reply, _scope), do: false

  defp reply_heading(0), do: "No replies yet"
  defp reply_heading(1), do: "1 reply"
  defp reply_heading(count), do: "#{count} replies"
end
