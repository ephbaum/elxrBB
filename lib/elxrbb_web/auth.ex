defmodule ElxrBBWeb.Auth do
  @moduledoc """
  Connects a browser to a session.

  The router runs `on_mount/4` before every page. It sets `@current_session` and
  `@current_account`, which are `nil` for a visitor who is not signed in.
  """

  use ElxrBBWeb, :verified_routes

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [put_flash: 3, redirect: 2]
  import Plug.Conn

  alias ElxrBB.Accounts
  alias ElxrBB.Board.Policy

  def on_mount(:default, _params, browser, socket) do
    {:cont, assign_session(socket, browser["token"])}
  end

  # For pages that only members may see.
  def on_mount(:required, _params, browser, socket) do
    socket = assign_session(socket, browser["token"])

    if socket.assigns.current_account do
      {:cont, socket}
    else
      {:halt, socket |> put_flash(:error, "Sign in first.") |> redirect(to: ~p"/sign-in")}
    end
  end

  # For pages that only moderators may see. Others learn nothing, not even that the
  # page exists.
  def on_mount(:staff, _params, browser, socket) do
    socket = assign_session(socket, browser["token"])
    account = socket.assigns.current_account

    if Policy.can?(account && account.user, :read_audit_log),
      do: {:cont, socket},
      else: raise(ElxrBBWeb.NotFoundError)
  end

  defp assign_session(socket, token) do
    case Accounts.fetch_session(token) do
      {:ok, session} -> assign(socket, current_session: session, current_account: session.account)
      :error -> assign(socket, current_session: nil, current_account: nil)
    end
  end

  @doc """
  Remembers a session in the browser's cookie.

  Everything that was in the cookie goes. Otherwise someone could prepare a cookie on
  a shared computer, and still know it after another person has signed in.
  """
  def sign_in(conn, token) do
    {:ok, session} = Accounts.fetch_session(token)

    conn
    |> end_session()
    |> put_session(:token, token)
    |> put_session(:live_socket_id, socket_id(session))
  end

  @doc "Ends the session of this browser, and closes the pages it has open."
  def sign_out(conn), do: end_session(conn)

  defp end_session(conn) do
    if token = get_session(conn, :token), do: disconnect(List.wrap(Accounts.sign_out(token)))
    Plug.CSRFProtection.delete_csrf_token()
    conn |> configure_session(renew: true) |> clear_session()
  end

  @doc "Closes the open pages of `sessions`. The browser connects again, as a visitor."
  def disconnect(sessions) do
    Enum.each(sessions, &ElxrBBWeb.Endpoint.broadcast(socket_id(&1), "disconnect", %{}))
  end

  # LiveView listens for "disconnect" on the topic that :live_socket_id names.
  defp socket_id(session), do: "session:#{session.id}"
end
