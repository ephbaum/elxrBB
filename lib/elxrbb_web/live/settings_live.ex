defmodule ElxrBBWeb.SettingsLive do
  @moduledoc "Where members set a password, if they want one."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Accounts
  alias ElxrBBWeb.Auth

  @impl true
  def mount(_params, _session, socket) do
    recent = Accounts.recent?(socket.assigns.current_session)
    {:ok, assign(socket, page_title: "Settings", recent: recent, form: empty_form())}
  end

  @impl true
  def handle_event("set_password", %{"account" => params}, socket) do
    case Accounts.set_password(socket.assigns.current_session, params) do
      {:ok, ended} ->
        Auth.disconnect(ended)
        message = "Your password is set. You are signed out everywhere else."
        {:noreply, socket |> put_flash(:info, message) |> assign(form: empty_form())}

      {:error, :sign_in_again} ->
        {:noreply, assign(socket, recent: false)}

      {:error, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: "account"))}
    end
  end

  def handle_event("set_preferences", %{"account" => params}, socket) do
    {:ok, account} = Accounts.set_preferences(socket.assigns.current_account, params)
    socket = put_flash(socket, :info, "Saved.")
    {:noreply, assign(socket, current_account: account)}
  end

  defp empty_form, do: to_form(%{}, as: "account")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Settings</h1>
      <p>You sign in with {@current_account.email}.</p>

      <h2>Email</h2>
      <.form for={%{}} id="preferences-form" phx-change="set_preferences">
        <label class="check">
          <input type="hidden" name="account[email_replies]" value="false" />
          <input
            type="checkbox"
            name="account[email_replies]"
            value="true"
            checked={@current_account.email_replies}
          /> Email me about replies that I have not seen after ten minutes
        </label>
      </.form>

      <h2>Password</h2>
      <p :if={!@recent}>
        To set a password, <.link href={~p"/sign-in"}>sign in again</.link>
        first. That proves it is still you.
      </p>
      <.form :if={@recent} for={@form} id="password-form" phx-submit="set_password">
        <p>You do not need one. It saves you the wait for an email.</p>
        <.input
          field={@form[:password]}
          type="password"
          label="New password, at least 12 characters"
          autocomplete="new-password"
          minlength="12"
          required
        />
        <button>Set password</button>
      </.form>
    </Layouts.app>
    """
  end
end
