defmodule ElxrBBWeb.UserLive do
  @moduledoc "One member, as everyone can see them. Moderators can act on them here."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events}
  alias ElxrBB.Board.Policy
  alias ElxrBBWeb.{NotFoundError, Param}

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:user, id})

    case Board.fetch_user(id) do
      {:ok, user} ->
        account = socket.assigns.current_account
        socket = assign(socket, user: user, page_title: user.username, form: empty_form())
        {:ok, assign(socket, me: account && account.user)}

      {:error, _reason} ->
        raise NotFoundError
    end
  end

  @impl true
  def handle_info({:event, event}, socket), do: {:noreply, assign(socket, user: event.record)}

  @impl true
  def handle_event(_event, _params, %{assigns: %{me: nil}} = socket), do: {:noreply, socket}

  def handle_event("suspend", %{"suspend" => %{"reason" => reason} = params}, socket) do
    case Board.suspend_user(socket.assigns.me.id, socket.assigns.user.id, reason) do
      {:error, %Ecto.Changeset{errors: errors}} ->
        {:noreply, assign(socket, form: to_form(params, as: "suspend", errors: errors))}

      result ->
        {:noreply, socket |> assign(form: empty_form()) |> report(result)}
    end
  end

  def handle_event("restore", _params, socket) do
    {:noreply, report(socket, Board.restore_user(socket.assigns.me.id, socket.assigns.user.id))}
  end

  def handle_event("set_role", %{"role" => role}, socket) do
    result = Board.set_role(socket.assigns.me.id, socket.assigns.user.id, role)
    {:noreply, report(socket, result)}
  end

  defp report(socket, {:ok, _user}), do: put_flash(socket, :info, "Done.")
  defp report(socket, {:error, _reason}), do: put_flash(socket, :error, "You cannot do that.")

  defp empty_form, do: to_form(%{}, as: "suspend")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>{@user.username}</h1>
      <p id="role">{String.capitalize("#{@user.role}")} since <.time at={@user.inserted_at} /></p>
      <p :if={@user.suspended_at} id="suspended">This member is suspended and cannot write.</p>

      <section :if={Policy.can?(@me, :suspend, @user)} aria-labelledby="suspend">
        <h2 id="suspend">Suspension</h2>
        <button :if={@user.suspended_at} phx-click="restore">Let them write again</button>
        <.form :if={!@user.suspended_at} for={@form} id="suspend-form" phx-submit="suspend">
          <.input field={@form[:reason]} label="Reason, for the audit log" maxlength="500" required />
          <button>Suspend</button>
        </.form>
      </section>

      <section :if={Policy.can?(@me, :set_role, @user)} aria-labelledby="set-role">
        <h2 id="set-role">Role</h2>
        <form id="role-form" phx-submit="set_role">
          <label for="new-role">New role</label>
          <select id="new-role" name="role">
            <option
              :for={role <- ~w(member moderator admin)}
              value={role}
              selected={role == "#{@user.role}"}
            >
              {role}
            </option>
          </select>
          <button>Change role</button>
        </form>
      </section>
    </Layouts.app>
    """
  end
end
