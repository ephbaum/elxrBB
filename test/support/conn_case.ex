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
    %{conn: Phoenix.ConnTest.build_conn()}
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
