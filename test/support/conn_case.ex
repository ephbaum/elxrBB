defmodule ElxrBBWeb.ConnCase do
  @moduledoc """
  The setup for tests that ask for pages.
  """

  use ExUnit.CaseTemplate

  alias ElxrBB.Accounts

  using do
    quote do
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
      import ElxrBBWeb.ConnCase

      @endpoint ElxrBBWeb.Endpoint
    end
  end

  setup tags do
    ElxrBB.DataCase.start_sandbox(tags)
    %{conn: from_somewhere(Phoenix.ConnTest.build_conn())}
  end

  # Every test has a visitor with another address, so none uses up another's limits.
  defp from_somewhere(conn) do
    ip = {10, :rand.uniform(255), :rand.uniform(255), :rand.uniform(255)}
    Plug.Test.put_peer_data(%{conn | remote_ip: ip}, %{address: ip, port: 0, ssl_cert: nil})
  end

  @doc "Makes a member with an account, and a browser in which they are signed in."
  def sign_in(conn, username) do
    email = "#{username}@example.com"
    link = Accounts.create_link(email)
    {:ok, user} = Accounts.register(link, %{username: username})
    {:ok, token} = Accounts.sign_in_with_link(link)

    {Phoenix.ConnTest.init_test_session(conn, token: token), user}
  end
end
