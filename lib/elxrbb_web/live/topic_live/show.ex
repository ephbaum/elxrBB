defmodule ElxrBBWeb.TopicLive.Show do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums
  alias ElxrBB.Forums.Reply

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

      <div class="flex items-start gap-4">
        <.vote_buttons
          post={@topic}
          kind={:topic}
          interactive={not is_nil(@current_scope)}
          class="flex-col pt-1"
        />
        <article class="prose max-w-none whitespace-pre-wrap">{@topic.body}</article>
      </div>

      <div class="mt-10 mb-2 flex items-baseline justify-between gap-4">
        <h2 class="text-lg font-semibold">{reply_heading(@replies_count)}</h2>

        <form
          :if={@replies_count > 1}
          id="reply-sort-form"
          phx-change="sort"
          class="flex items-center gap-2"
        >
          <label for="reply-order" class="text-sm text-base-content/70">Sort</label>
          <select id="reply-order" name="order" class="select select-sm select-bordered">
            <option
              :for={{value, label} <- Forums.reply_orders()}
              value={value}
              selected={@order == value}
            >
              {label}
            </option>
          </select>
        </form>
      </div>

      <.reply_thread
        replies={@reply_tree}
        current_scope={@current_scope}
        replying_to={@replying_to}
        reply_form={@reply_form}
      />

      <div :if={@current_scope} class="mt-8">
        <h3 class="mb-2 font-semibold">Post a reply</h3>
        <.reply_form_for form={@reply_form} target={nil} replying_to={@replying_to} />
      </div>

      <p :if={is_nil(@current_scope)} class="mt-8 text-base-content/70">
        <.link navigate={~p"/users/log-in"} class="link link-primary">Log in</.link>
        to join the conversation.
      </p>
    </Layouts.app>
    """
  end

  # Renders one level of the thread and calls itself for each reply's children.
  # The recursion terminates because `Reply.max_depth/0` bounds how deep the
  # tree the context hands us can be.
  attr :replies, :list, required: true
  attr :current_scope, :map, default: nil
  attr :replying_to, :any, default: nil
  attr :reply_form, :map, required: true
  attr :nested, :boolean, default: false

  defp reply_thread(assigns) do
    ~H"""
    <ul class={["space-y-4", @nested && "mt-4 border-l border-base-300 pl-4"]}>
      <li :for={reply <- @replies} id={"reply-#{reply.id}"}>
        <div class="flex items-start gap-4">
          <.vote_buttons
            post={reply}
            kind={:reply}
            interactive={not is_nil(@current_scope)}
            class="flex-col pt-1"
          />

          <div class="min-w-0 flex-1">
            <div class="flex items-baseline justify-between gap-4">
              <p class="text-sm text-base-content/70">
                {reply.user.username} · {format_datetime(reply.inserted_at)}
                <span :if={reply.descendants_count > 0} class="badge badge-ghost badge-sm ml-2">
                  {subtopic_count(reply.descendants_count)}
                </span>
              </p>

              <div class="flex shrink-0 gap-3 text-sm">
                <button
                  :if={@current_scope && reply.depth < Reply.max_depth()}
                  type="button"
                  phx-click="reply_to"
                  phx-value-id={reply.id}
                  class="link link-hover"
                >
                  Reply
                </button>
                <.link
                  :if={owns?(reply, @current_scope)}
                  navigate={~p"/replies/#{reply}/edit"}
                  class="link link-hover"
                >
                  Edit
                </.link>
                <button
                  :if={owns?(reply, @current_scope)}
                  type="button"
                  phx-click="delete_reply"
                  phx-value-id={reply.id}
                  data-confirm="Delete this reply and everything under it?"
                  class="link link-hover"
                >
                  Delete
                </button>
              </div>
            </div>

            <p class="mt-1 whitespace-pre-wrap">{reply.body}</p>

            <div :if={@replying_to == reply.id} class="mt-3">
              <.reply_form_for form={@reply_form} target={reply.id} replying_to={@replying_to} />
            </div>

            <.reply_thread
              :if={reply.children != []}
              replies={reply.children}
              current_scope={@current_scope}
              replying_to={@replying_to}
              reply_form={@reply_form}
              nested
            />
          </div>
        </div>
      </li>
    </ul>
    """
  end

  attr :form, :map, required: true
  attr :target, :any, default: nil
  attr :replying_to, :any, default: nil

  defp reply_form_for(assigns) do
    ~H"""
    <.form for={@form} id={form_id(@target)} phx-change="validate_reply" phx-submit="save_reply">
      <input type="hidden" name="parent_id" value={@target} />
      <.input
        field={@form[:body]}
        id={"#{form_id(@target)}-body"}
        type="textarea"
        rows={if @target, do: "3", else: "5"}
        aria-label="Reply body"
        required
      />
      <footer class="flex gap-2">
        <.button phx-disable-with="Posting..." variant="primary">
          {if @target, do: "Post reply", else: "Post"}
        </.button>
        <.button :if={@target} type="button" phx-click="cancel_reply">Cancel</.button>
      </footer>
    </.form>
    """
  end

  defp form_id(nil), do: "reply-form"
  defp form_id(parent_id), do: "reply-form-#{parent_id}"

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    topic = Forums.get_topic!(id)
    user = current_user(socket)

    {:ok,
     socket
     |> assign(:page_title, topic.title)
     |> assign(:topic, Forums.with_score(topic, user))
     |> assign(:owns_topic?, Forums.topic_owner?(topic, user))
     |> assign(:order, :oldest)
     |> assign(:replying_to, nil)
     |> assign_reply_form()
     |> load_replies()}
  end

  @impl true
  def handle_event("sort", %{"order" => order}, socket) do
    order = String.to_existing_atom(order)

    if Keyword.has_key?(Forums.reply_orders(), order) do
      {:noreply, socket |> assign(:order, order) |> load_replies()}
    else
      {:noreply, socket}
    end
  end

  def handle_event("reply_to", %{"id" => id}, socket) do
    case to_id(id) do
      nil ->
        {:noreply, socket}

      reply_id ->
        {:noreply,
         socket
         |> assign(:replying_to, reply_id)
         |> assign_reply_form()}
    end
  end

  def handle_event("cancel_reply", _params, socket) do
    {:noreply, socket |> assign(:replying_to, nil) |> assign_reply_form()}
  end

  def handle_event("validate_reply", %{"reply" => reply_params}, socket) do
    changeset = Forums.change_reply(%Reply{}, reply_params)
    {:noreply, assign(socket, reply_form: to_form(changeset, action: :validate))}
  end

  def handle_event("save_reply", %{"reply" => reply_params} = params, socket) do
    parent = parent_param(params)

    case Forums.create_reply(socket.assigns.topic, current_user(socket), reply_params,
           parent: parent
         ) do
      {:ok, _reply} ->
        {:noreply,
         socket
         |> assign(:replying_to, nil)
         |> assign_reply_form()
         |> load_replies()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, reply_form: to_form(changeset))}
    end
  end

  def handle_event("delete_reply", %{"id" => id}, socket) do
    reply = Forums.get_reply!(id)

    if Forums.reply_owner?(reply, current_user(socket)) do
      {:ok, _} = Forums.delete_reply(reply)
      {:noreply, load_replies(socket)}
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

  def handle_event("vote", %{"kind" => kind, "id" => id, "value" => value}, socket) do
    case {current_user(socket), to_id(id), to_id(value)} do
      {nil, _id, _value} ->
        {:noreply, put_flash(socket, :error, "You must be logged in to vote.")}

      {user, post_id, direction} when not is_nil(post_id) and direction in [-1, 1] ->
        {:noreply, cast_vote(socket, kind, post_id, direction, user)}

      _ ->
        {:noreply, socket}
    end
  end

  defp cast_vote(socket, "topic", id, value, user) do
    topic = socket.assigns.topic

    # The id arrives from the client, so check it against the topic this
    # LiveView actually loaded rather than trusting it to address anything.
    if topic.id == id do
      {:ok, topic} = Forums.vote(topic, user, value)
      assign(socket, :topic, topic)
    else
      socket
    end
  end

  defp cast_vote(socket, "reply", id, value, user) do
    topic_id = socket.assigns.topic.id

    # Same reasoning as above: a reply id from the client only counts if the
    # reply belongs to the topic this LiveView is showing.
    case Forums.get_reply(id) do
      %Reply{topic_id: ^topic_id} = reply ->
        {:ok, _} = Forums.vote(reply, user, value)
        load_replies(socket)

      _ ->
        socket
    end
  end

  defp cast_vote(socket, _kind, _id, _value, _user), do: socket

  defp load_replies(socket) do
    %{topic: topic, order: order} = socket.assigns
    tree = Forums.list_reply_tree(topic, current_user(socket), order_by: order)

    socket
    |> assign(:reply_tree, tree)
    |> assign(:replies_count, count_replies(tree))
  end

  defp count_replies(replies) do
    Enum.reduce(replies, 0, &(1 + &1.descendants_count + &2))
  end

  # Event payloads are strings in a browser, but a test can push an integer
  # and a hostile client can push anything at all.
  defp to_id(id) when is_integer(id), do: id

  defp to_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {value, ""} -> value
      _ -> nil
    end
  end

  defp to_id(_id), do: nil

  # `parent_id` rides in a hidden field, so it arrives as a string or as "".
  defp parent_param(%{"parent_id" => id}) when id not in [nil, ""], do: to_id(id)
  defp parent_param(_params), do: nil

  defp assign_reply_form(socket) do
    assign(socket, :reply_form, to_form(Forums.change_reply(%Reply{})))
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

  defp subtopic_count(1), do: "1 sub-reply"
  defp subtopic_count(count), do: "#{count} sub-replies"
end
