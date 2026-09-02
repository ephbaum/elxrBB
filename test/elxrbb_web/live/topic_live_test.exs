defmodule ElxrBBWeb.TopicLiveTest do
  use ElxrBBWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums

  describe "Show" do
    test "renders the topic and its replies to anonymous visitors", %{conn: conn} do
      topic = topic_fixture(title: "How do I Ecto?", body: "Asking for a friend.")
      reply = reply_fixture(topic: topic, body: "Read the docs.")

      {:ok, _lv, html} = live(conn, ~p"/topics/#{topic}")

      assert html =~ "How do I Ecto?"
      assert html =~ "Asking for a friend."
      assert html =~ "Read the docs."
      assert html =~ reply.user.username
      assert html =~ "1 reply"
      assert html =~ "Log in"
      refute html =~ "Post a reply"
    end

    test "offers the reply form to signed-in users", %{conn: conn} do
      topic = topic_fixture()

      {:ok, _lv, html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      assert html =~ "Post a reply"
      assert html =~ "No replies yet"
    end

    test "posting a reply appends it and updates the count", %{conn: conn} do
      topic = topic_fixture()
      user = user_fixture()
      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      html =
        lv
        |> form("#reply-form", reply: %{body: "Well said."})
        |> render_submit()

      assert html =~ "Well said."
      assert html =~ "1 reply"
      assert [%{body: "Well said.", user_id: user_id}] = Forums.list_replies(topic)
      assert user_id == user.id
    end

    test "an empty reply is rejected", %{conn: conn} do
      topic = topic_fixture()
      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      assert lv |> form("#reply-form", reply: %{body: ""}) |> render_submit() =~
               "can&#39;t be blank"

      assert Forums.list_replies(topic) == []
    end

    test "an author can delete their own reply", %{conn: conn} do
      user = user_fixture()
      topic = topic_fixture()
      reply = reply_fixture(topic: topic, user: user)

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      html = lv |> render_click("delete_reply", %{"id" => reply.id})

      refute html =~ reply.body
      assert Forums.list_replies(topic) == []
    end

    test "a visitor cannot delete someone else's reply", %{conn: conn} do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      assert lv |> render_click("delete_reply", %{"id" => reply.id}) =~
               "You can only delete your own replies."

      assert [_] = Forums.list_replies(topic)
    end

    test "an author sees edit and delete controls for their topic", %{conn: conn} do
      user = user_fixture()
      topic = topic_fixture(user: user)

      {:ok, _lv, html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      assert html =~ ~p"/topics/#{topic}/edit"
      assert html =~ "Delete"
    end

    test "another user does not see them", %{conn: conn} do
      topic = topic_fixture()

      {:ok, _lv, html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      refute html =~ ~p"/topics/#{topic}/edit"
    end

    test "an author can delete their topic and lands back on the forum", %{conn: conn} do
      user = user_fixture()
      topic = topic_fixture(user: user)

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      assert {:error, {:live_redirect, %{to: to}}} = render_click(lv, "delete_topic", %{})
      assert to == ~p"/forums/#{topic.forum_id}"
      assert_raise Ecto.NoResultsError, fn -> Forums.get_topic!(topic.id) end
    end

    test "a non-author cannot delete the topic", %{conn: conn} do
      topic = topic_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      assert render_click(lv, "delete_topic", %{}) =~ "You can only delete your own topics."
      assert Forums.get_topic!(topic.id)
    end
  end

  describe "Form" do
    test "redirects anonymous visitors to log in" do
      forum = forum_fixture()

      assert {:error, {:redirect, %{to: "/users/log-in"}}} =
               live(build_conn(), ~p"/forums/#{forum}/topics/new")
    end

    test "creates a topic in the forum", %{conn: conn} do
      forum = forum_fixture()
      user = user_fixture()
      conn = log_in_user(conn, user)

      {:ok, lv, _html} = live(conn, ~p"/forums/#{forum}/topics/new")

      assert lv |> form("#topic-form", topic: %{title: "", body: ""}) |> render_change() =~
               "can&#39;t be blank"

      assert {:error, {:live_redirect, %{to: to}}} =
               lv
               |> form("#topic-form", topic: %{title: "First post", body: "Hello world"})
               |> render_submit()

      assert [topic] = Forums.list_topics(forum)
      assert to == ~p"/topics/#{topic}"
      assert topic.title == "First post"
      assert topic.user_id == user.id
    end

    test "an author can edit their topic", %{conn: conn} do
      user = user_fixture()
      topic = topic_fixture(user: user)

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}/edit")

      assert {:error, {:live_redirect, %{to: to}}} =
               lv |> form("#topic-form", topic: %{title: "Edited"}) |> render_submit()

      assert to == ~p"/topics/#{topic}"
      assert Forums.get_topic!(topic.id).title == "Edited"
    end

    test "another user is bounced out of the edit form", %{conn: conn} do
      topic = topic_fixture()

      assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
               conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}/edit")

      assert to == ~p"/topics/#{topic}"
      assert flash["error"] == "You can only edit your own topics."
    end
  end
end
