defmodule ElxrBBWeb.NotificationsTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.{Board, Notifications}

  setup %{conn: conn} do
    n = System.unique_integer([:positive])
    {member, ada} = sign_in(conn, "ada#{n}")
    {:ok, bob} = Board.create_user(%{username: "bob#{n}"})
    {:ok, forum} = Board.create_forum(%{name: "Forum #{n}"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Topic #{n}", body: "By ada"})

    %{member: member, ada: ada, bob: bob, topic: topic}
  end

  test "a reply shows on every page that is open, and in the list", context do
    %{member: member, bob: bob, topic: topic} = context
    pages = for path <- ["/", "/settings", "/notifications"], do: open(member, path)
    refute has_element?(hd(pages), "#unread", "new")

    reply(topic, bob)
    for page <- pages, do: assert(has_element?(page, "#unread[role=status]", "(1 new)"))

    list = List.last(pages)
    assert has_element?(list, "li", "New: #{bob.username} in #{topic.title}")
    list |> element("button", "Mark all as read") |> render_click()
    for page <- pages, do: refute(has_element?(page, "#unread", "new"))
    assert has_element?(list, "li", "#{bob.username} in #{topic.title}")
  end

  test "opening the topic marks its replies as read", context do
    %{member: member, ada: ada, bob: bob, topic: topic} = context
    reply(topic, bob)
    front = open(member, "/")
    assert has_element?(front, "#unread", "(1 new)")

    open(member, "/topics/#{topic.id}")
    refute has_element?(front, "#unread", "new")
    assert Notifications.count_unread(ada.id) == 0
  end

  test "a visitor has no list", %{conn: conn} do
    refute conn |> open("/") |> has_element?("#unread")
    assert {:error, {:redirect, %{to: "/sign-in"}}} = live(conn, "/notifications")
  end

  test "a member can turn off the emails", %{member: member, ada: ada} do
    page = open(member, "/settings")
    page |> form("#preferences-form") |> render_change(%{account: %{email_replies: "false"}})

    assert ElxrBB.Accounts.reply_address(ada.id) == :none
    refute has_element?(page, "input[type=checkbox][checked]")
  end

  defp open(conn, path) do
    {:ok, page, _html} = live(conn, path)
    page
  end

  defp reply(topic, user) do
    {:ok, _post} = Board.create_post(topic.id, user.id, %{body: "Hi"})
    Oban.drain_queue(queue: :notifications)
  end
end
