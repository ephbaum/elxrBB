defmodule ElxrBBWeb.LeavingTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.Board

  test "a member deletes their account in the settings", %{conn: conn} do
    name = "ada#{System.unique_integer([:positive])}"
    {member, user} = sign_in(conn, name)
    {:ok, forum} = Board.create_forum(%{name: "Forum of #{name}"})
    {:ok, topic} = Board.create_topic(forum.id, user.id, %{title: "Hello", body: "First"})
    {:ok, profile, _html} = live(conn, "/users/#{user.id}")
    {:ok, page, _html} = live(member, "/settings")

    member = page |> form("#delete-form") |> submit_form(member)
    assert redirected_to(member) == "/"
    assert Plug.Conn.get_session(member, :token) == nil
    assert has_element?(profile, "h1", "deleted user #{user.id}")

    {:ok, page, _html} = live(member, "/")
    assert has_element?(page, ".flash[role=status]", "Your account is deleted.")
    assert has_element?(page, "nav a", "Sign in")

    {:ok, _page, html} = live(conn, "/topics/#{topic.id}")
    assert html =~ "First"
    refute html =~ name
  end

  test "an admin sees why they cannot", %{conn: conn} do
    {admin, user} = sign_in(conn, "admin#{System.unique_integer([:positive])}")
    {:ok, _user} = Board.set_role(:system, user.id, :admin)

    {:ok, page, html} = live(admin, "/settings")
    assert html =~ "Ask another admin"
    refute has_element?(page, "#delete-form")
    assert admin |> post("/delete-account") |> redirected_to() == "/settings"
    assert {:ok, %{deleted_at: nil}} = Board.fetch_user(user.id)
  end

  test "a visitor has nothing to delete", %{conn: conn} do
    assert conn |> post("/delete-account") |> redirected_to() == "/sign-in"
  end
end
