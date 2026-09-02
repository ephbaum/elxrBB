defmodule ElxrBBWeb.ForumLive.Form do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums
  alias ElxrBB.Forums.Forum

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        {@page_title}
        <:subtitle>Forums group topics by theme. Name it for what belongs inside.</:subtitle>
      </.header>

      <.form for={@form} id="forum-form" phx-change="validate" phx-submit="save">
        <.input field={@form[:name]} type="text" label="Name" />
        <.input field={@form[:description]} type="textarea" label="Description" />
        <footer>
          <.button phx-disable-with="Saving..." variant="primary">Save Forum</.button>
          <.button navigate={return_path(@return_to, @forum)}>Cancel</.button>
        </footer>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:return_to, return_to(params["return_to"]))
     |> apply_action(socket.assigns.live_action, params)}
  end

  defp return_to("show"), do: "show"
  defp return_to(_), do: "index"

  defp apply_action(socket, :edit, %{"id" => id}) do
    forum = Forums.get_forum!(id)

    socket
    |> assign(:page_title, "Edit Forum")
    |> assign(:forum, forum)
    |> assign(:form, to_form(Forums.change_forum(forum)))
  end

  defp apply_action(socket, :new, _params) do
    forum = %Forum{}

    socket
    |> assign(:page_title, "New Forum")
    |> assign(:forum, forum)
    |> assign(:form, to_form(Forums.change_forum(forum)))
  end

  @impl true
  def handle_event("validate", %{"forum" => forum_params}, socket) do
    changeset = Forums.change_forum(socket.assigns.forum, forum_params)
    {:noreply, assign(socket, form: to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"forum" => forum_params}, socket) do
    save_forum(socket, socket.assigns.live_action, forum_params)
  end

  defp save_forum(socket, :edit, forum_params) do
    case Forums.update_forum(socket.assigns.forum, forum_params) do
      {:ok, forum} ->
        {:noreply,
         socket
         |> put_flash(:info, "Forum updated successfully")
         |> push_navigate(to: return_path(socket.assigns.return_to, forum))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp save_forum(socket, :new, forum_params) do
    case Forums.create_forum(forum_params) do
      {:ok, forum} ->
        {:noreply,
         socket
         |> put_flash(:info, "Forum created successfully")
         |> push_navigate(to: return_path(socket.assigns.return_to, forum))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp return_path("index", _forum), do: ~p"/forums"
  defp return_path("show", forum), do: ~p"/forums/#{forum}"
end
