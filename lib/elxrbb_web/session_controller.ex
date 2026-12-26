defmodule ElxrBBWeb.SessionController do
  @moduledoc """
  Signs people in and out.

  Only the answer to an ordinary request can set a cookie, and a live page is not
  one. So these are the requests that do not go to a LiveView.
  """

  use ElxrBBWeb, :controller

  alias ElxrBB.Accounts
  alias ElxrBBWeb.{Auth, ClientIP, Limits}

  def create(conn, %{"token" => token}) when is_binary(token) do
    case Accounts.sign_in_with_link(token) do
      {:ok, token} -> welcome(conn, token)
      :error -> refuse(conn, "That link has been used, or is too old. Ask for a new one.")
    end
  end

  def create(conn, %{"email" => email, "password" => password})
      when is_binary(email) and is_binary(password) do
    with {:limit, :ok} <- {:limit, Limits.password(ClientIP.get(conn), email)},
         {:ok, token} <- Accounts.sign_in_with_password(email, password) do
      welcome(conn, token)
    else
      {:limit, :error} -> refuse(conn, "Too many attempts. Wait 15 minutes, or use a link.")
      :error -> refuse(conn, "The email address or the password is wrong.")
    end
  end

  def create(conn, _params), do: refuse(conn, "Something was missing. Try again.")

  def delete(conn, _params) do
    conn |> Auth.sign_out() |> put_flash(:info, "You are signed out.") |> redirect(to: ~p"/")
  end

  def delete_account(conn, _params) do
    with {:ok, session} <- Accounts.fetch_session(get_session(conn, :token)),
         {:ok, ended} <- Accounts.delete_account(session) do
      Auth.disconnect(ended)

      conn
      |> Auth.sign_out()
      |> put_flash(:info, "Your account is deleted.")
      |> redirect(to: ~p"/")
    else
      :error ->
        refuse(conn, "Sign in first.")

      {:error, :sign_in_again} ->
        refuse(conn, "Sign in again first. That proves it is still you.")

      {:error, _reason} ->
        conn |> put_flash(:error, "You cannot do that.") |> redirect(to: ~p"/settings")
    end
  end

  defp welcome(conn, token) do
    conn |> Auth.sign_in(token) |> put_flash(:info, "You are signed in.") |> redirect(to: ~p"/")
  end

  defp refuse(conn, message) do
    conn |> put_flash(:error, message) |> redirect(to: ~p"/sign-in")
  end
end
