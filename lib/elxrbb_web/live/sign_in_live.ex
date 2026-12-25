defmodule ElxrBBWeb.SignInLive do
  @moduledoc "Asks for an email address, and sends a link to it."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Accounts
  alias ElxrBBWeb.Limits

  @impl true
  def mount(_params, _session, socket) do
    %{address: ip} = get_connect_info(socket, :peer_data)
    form = to_form(%{}, as: "link")
    {:ok, assign(socket, page_title: "Sign in", sent_to: nil, form: form, ip: ip)}
  end

  @impl true
  def handle_event("send_link", %{"link" => params}, socket) do
    with :ok <- Limits.link(socket.assigns.ip, params["email"]),
         {:ok, email} <- Accounts.request_link(params) do
      {:noreply, assign(socket, sent_to: email)}
    else
      :error ->
        {:noreply, put_flash(socket, :error, "Too many links. Try again in 15 minutes.")}

      {:error, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: "link"))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Sign in</h1>
      <p :if={@sent_to} id="sent" role="status">
        We sent a link to {@sent_to}. It works for {Accounts.link_minutes()} minutes.
      </p>

      <.form :if={!@sent_to} for={@form} id="link-form" phx-submit="send_link">
        <p>We send you a link. If you are new here, it also makes your account.</p>
        <.input field={@form[:email]} type="email" label="Email" autocomplete="email" required />
        <button>Send me a link</button>
      </.form>

      <details>
        <summary>I have a password</summary>
        <.form for={%{}} id="password-form" action={~p"/session"}>
          <label for="email">Email</label>
          <input type="email" id="email" name="email" autocomplete="username" required />
          <label for="password">Password</label>
          <input
            type="password"
            id="password"
            name="password"
            autocomplete="current-password"
            required
          />
          <button>Sign in</button>
        </.form>
      </details>
    </Layouts.app>
    """
  end
end
