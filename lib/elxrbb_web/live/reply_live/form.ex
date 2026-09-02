defmodule ElxrBBWeb.ReplyLive.Form do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Edit reply
        <:subtitle>in {@reply.topic.title}</:subtitle>
      </.header>

      <.form for={@form} id="reply-form" phx-change="validate" phx-submit="save">
        <.input field={@form[:body]} type="textarea" label="Reply" rows="8" required />
        <footer>
          <.button phx-disable-with="Saving..." variant="primary">Save reply</.button>
          <.button navigate={~p"/topics/#{@reply.topic_id}"}>Cancel</.button>
        </footer>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    reply = Forums.get_reply!(id)

    if Forums.reply_owner?(reply, socket.assigns.current_scope.user) do
      {:ok,
       socket
       |> assign(:page_title, "Edit reply")
       |> assign(:reply, reply)
       |> assign(:form, to_form(Forums.change_reply(reply)))}
    else
      {:ok,
       socket
       |> put_flash(:error, "You can only edit your own replies.")
       |> push_navigate(to: ~p"/topics/#{reply.topic_id}")}
    end
  end

  @impl true
  def handle_event("validate", %{"reply" => reply_params}, socket) do
    changeset = Forums.change_reply(socket.assigns.reply, reply_params)
    {:noreply, assign(socket, form: to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"reply" => reply_params}, socket) do
    %{reply: reply, current_scope: %{user: user}} = socket.assigns

    # Re-checked on save: the mount-time check only decided what to render.
    if Forums.reply_owner?(reply, user) do
      case Forums.update_reply(reply, reply_params) do
        {:ok, reply} ->
          {:noreply,
           socket
           |> put_flash(:info, "Reply updated successfully")
           |> push_navigate(to: ~p"/topics/#{reply.topic_id}")}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, form: to_form(changeset))}
      end
    else
      {:noreply,
       socket
       |> put_flash(:error, "You can only edit your own replies.")
       |> push_navigate(to: ~p"/topics/#{reply.topic_id}")}
    end
  end
end
