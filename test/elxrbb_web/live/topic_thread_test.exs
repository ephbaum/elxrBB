defmodule ElxrBBWeb.TopicThreadTest do
  use ElxrBBWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums
  alias ElxrBB.Forums.Reply

  describe "threaded replies" do
    test "renders nested replies inside their parents", %{conn: conn} do
      topic = topic_fixture()
      parent = reply_fixture(topic: topic, body: "the parent")
      child = reply_fixture(parent: parent, body: "the child")

      {:ok, _lv, html} = live(conn, ~p"/topics/#{topic}")

      assert html =~ "the parent"
      assert html =~ "the child"
      assert html =~ ~s(id="reply-#{parent.id}")
      assert html =~ ~s(id="reply-#{child.id}")
      assert html =~ "1 sub-reply"
      assert html =~ "2 replies"
    end

    test "the reply action opens a nested form and posts under that reply", %{conn: conn} do
      topic = topic_fixture()
      parent = reply_fixture(topic: topic)
      user = user_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      html =
        lv
        |> element("button[phx-click='reply_to'][phx-value-id='#{parent.id}']")
        |> render_click()

      assert html =~ ~s(id="reply-form-#{parent.id}")

      html =
        lv
        |> form("#reply-form-#{parent.id}", reply: %{body: "nested answer"})
        |> render_submit()

      assert html =~ "nested answer"

      assert [root] = Forums.list_reply_tree(topic)
      assert [nested] = root.children
      assert nested.body == "nested answer"
      assert nested.user_id == user.id
      assert nested.depth == 1
    end

    test "cancelling closes the nested form", %{conn: conn} do
      topic = topic_fixture()
      parent = reply_fixture(topic: topic)

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> render_click("reply_to", %{"id" => parent.id})
      html = lv |> render_click("cancel_reply", %{})

      refute html =~ ~s(id="reply-form-#{parent.id}")
    end

    test "no reply action is offered at the maximum depth", %{conn: conn} do
      deepest =
        Enum.reduce(1..Reply.max_depth(), reply_fixture(), fn _, parent ->
          reply_fixture(parent: parent)
        end)

      {:ok, _lv, html} =
        conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{deepest.topic_id}")

      # The deepest reply is on the page, but without a reply action.
      assert html =~ ~s(id="reply-#{deepest.id}")
      refute html =~ ~s(phx-click="reply_to" phx-value-id="#{deepest.id}")
    end

    test "the top-level form still posts at depth zero", %{conn: conn} do
      topic = topic_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> form("#reply-form", reply: %{body: "top level"}) |> render_submit()

      assert [%{depth: 0, parent_id: nil, body: "top level"}] = Forums.list_replies(topic)
    end

    test "deleting a reply removes its children from the page", %{conn: conn} do
      user = user_fixture()
      topic = topic_fixture()
      parent = reply_fixture(topic: topic, user: user, body: "parent post")
      reply_fixture(parent: parent, body: "child post")

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/topics/#{topic}")

      html = lv |> render_click("delete_reply", %{"id" => parent.id})

      refute html =~ "parent post"
      refute html =~ "child post"
      assert html =~ "No replies yet"
    end

    test "the reply count includes nested replies", %{conn: conn} do
      topic = topic_fixture()
      parent = reply_fixture(topic: topic)
      child = reply_fixture(parent: parent)
      reply_fixture(parent: child)

      {:ok, _lv, html} = live(conn, ~p"/topics/#{topic}")

      assert html =~ "3 replies"
    end

    test "sorting reorders siblings", %{conn: conn} do
      topic = topic_fixture()
      first = reply_fixture(topic: topic, body: "alpha post")
      second = reply_fixture(topic: topic, body: "beta post")

      {:ok, lv, html} = live(conn, ~p"/topics/#{topic}")
      assert index_of(html, "alpha post") < index_of(html, "beta post")

      html = lv |> form("#reply-sort-form", %{"order" => "newest"}) |> render_change()
      assert index_of(html, "beta post") < index_of(html, "alpha post")

      {:ok, _} = Forums.vote(first, user_fixture(), 1)

      html = lv |> form("#reply-sort-form", %{"order" => "score"}) |> render_change()
      assert index_of(html, "alpha post") < index_of(html, "beta post")

      assert second.id
    end
  end

  describe "voting" do
    test "shows scores to anonymous readers without controls", %{conn: conn} do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)
      {:ok, _} = Forums.vote(reply, user_fixture(), 1)

      {:ok, _lv, html} = live(conn, ~p"/topics/#{topic}")

      assert html =~ "Score 1"
      refute html =~ ~s(aria-label="Upvote")
    end

    test "a signed-in reader can upvote the topic", %{conn: conn} do
      topic = topic_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      html = lv |> render_click("vote", %{"kind" => "topic", "id" => topic.id, "value" => "1"})

      assert html =~ "Score 1"
      assert Forums.with_score(Forums.get_topic!(topic.id)).score == 1
    end

    test "voting the same way twice takes the vote back", %{conn: conn} do
      topic = topic_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> render_click("vote", %{"kind" => "topic", "id" => topic.id, "value" => "1"})
      html = lv |> render_click("vote", %{"kind" => "topic", "id" => topic.id, "value" => "1"})

      assert html =~ "Score 0"
      assert Forums.with_score(Forums.get_topic!(topic.id)).score == 0
    end

    test "a reply can be voted on independently", %{conn: conn} do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> render_click("vote", %{"kind" => "reply", "id" => reply.id, "value" => "-1"})

      assert Forums.with_score(Forums.get_reply!(reply.id)).score == -1
      assert Forums.with_score(Forums.get_topic!(topic.id)).score == 0
    end

    test "an anonymous visitor pushing the event is refused", %{conn: conn} do
      topic = topic_fixture()

      {:ok, lv, _html} = live(conn, ~p"/topics/#{topic}")

      assert lv |> render_click("vote", %{"kind" => "topic", "id" => topic.id, "value" => "1"}) =~
               "You must be logged in to vote."

      assert Forums.with_score(Forums.get_topic!(topic.id)).score == 0
    end

    test "a vote aimed at another topic's reply is ignored", %{conn: conn} do
      topic = topic_fixture()
      elsewhere = reply_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> render_click("vote", %{"kind" => "reply", "id" => elsewhere.id, "value" => "1"})

      assert Forums.with_score(Forums.get_reply!(elsewhere.id)).score == 0
    end

    test "a vote aimed at another topic is ignored", %{conn: conn} do
      topic = topic_fixture()
      other = topic_fixture()

      {:ok, lv, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/topics/#{topic}")

      lv |> render_click("vote", %{"kind" => "topic", "id" => other.id, "value" => "1"})

      assert Forums.with_score(Forums.get_topic!(other.id)).score == 0
    end
  end

  describe "forum listing" do
    test "shows topic scores and can sort by them", %{conn: conn} do
      forum = forum_fixture()
      popular = topic_fixture(forum: forum, title: "Popular topic")
      _quiet = topic_fixture(forum: forum, title: "Quiet topic")

      {:ok, _} = Forums.vote(popular, user_fixture(), 1)
      {:ok, _} = Forums.vote(popular, user_fixture(), 1)

      {:ok, lv, html} = live(conn, ~p"/forums/#{forum}")
      assert html =~ "Score 2"

      html = lv |> form("#topic-sort-form", %{"order" => "score"}) |> render_change()
      assert index_of(html, "Popular topic") < index_of(html, "Quiet topic")
    end
  end

  defp index_of(html, needle) do
    case :binary.match(html, needle) do
      {at, _} -> at
      :nomatch -> flunk("#{inspect(needle)} not found in rendered page")
    end
  end
end
