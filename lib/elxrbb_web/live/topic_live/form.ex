defmodule ElxrBBWeb.TopicLive.Form do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums
  alias ElxrBB.Forums.Topic

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        {@page_title}
        <:subtitle>in {@forum.name}</:subtitle>
      </.header>

      <.form for={@form} id="topic-form" phx-change="validate" phx-submit="save">
        <.input field={@form[:title]} type="text" label="Title" required />
        <.input field={@form[:body]} type="textarea" label="Body" rows="12" required />
        <footer>
          <.button phx-disable-with="Saving..." variant="primary">Save topic</.button>
          <.button navigate={cancel_path(@topic, @forum)}>Cancel</.button>
        </footer>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    {:ok, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, %{"forum_id" => forum_id}) do
    forum = Forums.get_forum!(forum_id)
    topic = %Topic{forum_id: forum.id}

    socket
    |> assign(:page_title, "New topic")
    |> assign(:forum, forum)
    |> assign(:topic, topic)
    |> assign(:form, to_form(Forums.change_topic(topic)))
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    topic = Forums.get_topic!(id)

    if Forums.topic_owner?(topic, socket.assigns.current_scope.user) do
      socket
      |> assign(:page_title, "Edit topic")
      |> assign(:forum, topic.forum)
      |> assign(:topic, topic)
      |> assign(:form, to_form(Forums.change_topic(topic)))
    else
      socket
      |> put_flash(:error, "You can only edit your own topics.")
      |> push_navigate(to: ~p"/topics/#{topic}")
    end
  end

  @impl true
  def handle_event("validate", %{"topic" => topic_params}, socket) do
    changeset = Forums.change_topic(socket.assigns.topic, topic_params)
    {:noreply, assign(socket, form: to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"topic" => topic_params}, socket) do
    save_topic(socket, socket.assigns.live_action, topic_params)
  end

  defp save_topic(socket, :new, topic_params) do
    %{forum: forum, current_scope: %{user: user}} = socket.assigns

    case Forums.create_topic(forum, user, topic_params) do
      {:ok, topic} ->
        {:noreply,
         socket
         |> put_flash(:info, "Topic created successfully")
         |> push_navigate(to: ~p"/topics/#{topic}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp save_topic(socket, :edit, topic_params) do
    %{topic: topic, current_scope: %{user: user}} = socket.assigns

    # Re-checked on save: the mount-time check only decided what to render.
    if Forums.topic_owner?(topic, user) do
      case Forums.update_topic(topic, topic_params) do
        {:ok, topic} ->
          {:noreply,
           socket
           |> put_flash(:info, "Topic updated successfully")
           |> push_navigate(to: ~p"/topics/#{topic}")}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, form: to_form(changeset))}
      end
    else
      {:noreply,
       socket
       |> put_flash(:error, "You can only edit your own topics.")
       |> push_navigate(to: ~p"/topics/#{topic}")}
    end
  end

  defp cancel_path(%Topic{id: nil}, forum), do: ~p"/forums/#{forum}"
  defp cancel_path(topic, _forum), do: ~p"/topics/#{topic}"
end
