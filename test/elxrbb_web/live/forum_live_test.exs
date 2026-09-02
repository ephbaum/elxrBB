defmodule ElxrBBWeb.ForumLiveTest do
  use ElxrBBWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums

  describe "Index" do
    test "lists forums with their topic counts to anonymous visitors", %{conn: conn} do
      forum = forum_fixture()
      topic_fixture(forum: forum)

      {:ok, _lv, html} = live(conn, ~p"/forums")

      assert html =~ forum.name
      assert html =~ forum.description
      assert html =~ "1 topic"
      refute html =~ "New forum"
    end

    test "offers the new forum action to signed-in users", %{conn: conn} do
      {:ok, _lv, html} = conn |> log_in_user(user_fixture()) |> live(~p"/forums")

      assert html =~ "New forum"
    end

    test "says so when there are no forums", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/forums")
      assert html =~ "No forums yet"
    end
  end

  describe "Form" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, user_fixture())}
    end

    test "redirects anonymous visitors to log in" do
      assert {:error, {:redirect, %{to: "/users/log-in"}}} =
               live(build_conn(), ~p"/forums/new")
    end

    test "creates a forum", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/forums/new")

      assert lv
             |> form("#forum-form", forum: %{name: "", description: ""})
             |> render_change() =~ "can&#39;t be blank"

      {:ok, _lv, html} =
        lv
        |> form("#forum-form", forum: %{name: "Elixir", description: "Talk about Elixir"})
        |> render_submit()
        |> follow_redirect(conn, ~p"/forums")

      assert html =~ "Forum created successfully"
      assert html =~ "Elixir"
    end

    test "updates a forum", %{conn: conn} do
      forum = forum_fixture()
      {:ok, lv, _html} = live(conn, ~p"/forums/#{forum}/edit")

      {:ok, _lv, html} =
        lv
        |> form("#forum-form", forum: %{name: "Renamed"})
        |> render_submit()
        |> follow_redirect(conn, ~p"/forums")

      assert html =~ "Forum updated successfully"
      assert html =~ "Renamed"
    end
  end

  describe "Show" do
    test "lists the forum's topics", %{conn: conn} do
      forum = forum_fixture()
      topic = topic_fixture(forum: forum)
      reply_fixture(topic: topic)
      _elsewhere = topic_fixture(title: "Somewhere else")

      {:ok, _lv, html} = live(conn, ~p"/forums/#{forum}")

      assert html =~ forum.name
      assert html =~ topic.title
      assert html =~ "1 reply"
      assert html =~ topic.user.username
      refute html =~ "Somewhere else"
    end

    test "hides posting actions from anonymous visitors", %{conn: conn} do
      forum = forum_fixture()

      {:ok, _lv, html} = live(conn, ~p"/forums/#{forum}")

      assert html =~ "Nothing has been posted here yet"
      refute html =~ "New topic"
    end

    test "shows posting actions to signed-in users", %{conn: conn} do
      forum = forum_fixture()

      {:ok, _lv, html} =
        conn |> log_in_user(user_fixture()) |> live(~p"/forums/#{forum}")

      assert html =~ "New topic"
    end

    test "raises when the forum does not exist", %{conn: conn} do
      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/forums/0") end
    end
  end

  describe "deleting a forum" do
    test "takes its topics with it", %{conn: _conn} do
      forum = forum_fixture()
      topic = topic_fixture(forum: forum)

      assert {:ok, _} = Forums.delete_forum(forum)
      assert_raise Ecto.NoResultsError, fn -> Forums.get_topic!(topic.id) end
    end
  end
end
