defmodule ElxrBBWeb.ModerationTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.Board

  setup %{conn: conn} do
    n = System.unique_integer([:positive])
    {member, ada} = sign_in(conn, "ada#{n}")
    {moderator, mod} = sign_in(conn, "mod#{n}")
    {admin, boss} = sign_in(conn, "boss#{n}")
    {:ok, _user} = Board.set_role(:system, mod.id, :moderator)
    {:ok, _user} = Board.set_role(:system, boss.id, :admin)
    {:ok, forum} = Board.create_forum(%{name: "Forum #{n}"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Topic #{n}", body: "By ada"})
    [post] = Board.list_posts(topic.id)

    %{member: member, moderator: moderator, admin: admin, ada: ada, topic: topic, post: post}
  end

  test "a moderator removes a post and says why", context do
    %{conn: conn, moderator: moderator, ada: ada, topic: topic, post: post} = context
    visitor = open(conn, "/topics/#{topic.id}")
    page = open(moderator, "/topics/#{topic.id}")
    refute has_element?(page, "#post-#{post.id} button", "Edit")

    page |> element("#post-#{post.id} button", "Remove") |> render_click()
    assert has_element?(page, "#write label", "Why do you remove the post by #{ada.username}?")
    assert page |> form("#write", post: %{body: " "}) |> render_submit() =~ "can&#39;t be blank"
    page |> form("#write", post: %{body: "Rude"}) |> render_submit()

    assert has_element?(visitor, "#post-#{post.id}", "A moderator removed this post.")
    refute render(visitor) =~ "Rude"

    log = open(moderator, "/audit")
    assert has_element?(log, "li", "removed a post by #{ada.username} in “#{topic.title}”")
    assert has_element?(log, "li", "Reason: Rude")
  end

  test "a moderator who cleans up is not stopped by the limit", context do
    %{moderator: moderator, topic: topic} = context
    page = open(moderator, "/topics/#{topic.id}")
    for n <- 1..21, do: page |> form("#write", post: %{body: "Post #{n}"}) |> render_submit()

    refute has_element?(page, "[role=alert]")
    assert has_element?(page, "article", "Post 21")
  end

  test "locking a topic takes the form away from members", context do
    %{member: member, moderator: moderator, topic: topic} = context
    [reader, page] = for conn <- [member, moderator], do: open(conn, "/topics/#{topic.id}")
    assert has_element?(reader, "#write")
    refute has_element?(reader, "button", "Lock this topic")

    page |> element("button", "Lock this topic") |> render_click()
    assert has_element?(reader, "#locked", "This topic is locked.")
    refute has_element?(reader, "#write")
    assert has_element?(page, "#write")

    page |> element("button", "Unlock this topic") |> render_click()
    assert has_element?(reader, "#write")
  end

  test "a moderator suspends a member on their page", context do
    %{member: member, moderator: moderator, ada: ada, topic: topic} = context
    writing = open(member, "/topics/#{topic.id}")
    page = open(moderator, "/users/#{ada.id}")
    refute has_element?(page, "#role-form")

    page |> form("#suspend-form", suspend: %{reason: "Spam"}) |> render_submit()
    assert has_element?(page, "#suspended")

    # The member's page was open before, and still has the form.
    html = writing |> form("#write", post: %{body: "More spam"}) |> render_submit()
    assert html =~ "You cannot do that."
    assert member |> open("/topics/#{topic.id}") |> render() =~ "You are suspended"

    page |> element("button", "Let them write again") |> render_click()
    refute has_element?(page, "#suspended")
  end

  test "an admin gives out roles and opens forums", %{admin: admin, ada: ada} do
    page = open(admin, "/users/#{ada.id}")
    page |> form("#role-form", role: "moderator") |> render_submit()
    assert has_element?(page, "#role", "Moderator")

    front = open(admin, "/")
    name = "News #{System.unique_integer([:positive])}"
    form = form(front, "#forum-form", forum: %{name: name})
    assert {:ok, _page, html} = form |> render_submit() |> follow_redirect(admin)
    assert html =~ name
  end

  test "members have none of this, even if they send the events", context do
    %{conn: conn, member: member, ada: ada, topic: topic} = context
    {:ok, bob} = Board.create_user(%{username: "bob#{System.unique_integer([:positive])}"})

    for visitor <- [conn, member], do: assert_error_sent(404, fn -> get(visitor, "/audit") end)

    page = open(member, "/users/#{bob.id}")
    refute has_element?(page, "main button")
    render_click(page, "suspend", %{"suspend" => %{"reason" => "x"}})
    render_click(page, "set_role", %{"role" => "admin"})
    page |> render_click("restore", %{}) |> Kernel.=~("You cannot do that.") |> assert()

    member |> open("/topics/#{topic.id}") |> render_click("lock", %{})
    member |> open("/") |> render_click("open", %{"forum" => %{"name" => "Mine"}})

    assert Board.fetch_user(bob.id) == {:ok, bob}
    assert {:ok, %{locked_at: nil}} = Board.fetch_topic(topic.id)
    refute Enum.any?(Board.list_forums(), &(&1.name == "Mine"))
    assert {:ok, %{role: :member}} = Board.fetch_user(ada.id)
  end

  defp open(conn, path) do
    {:ok, page, _html} = live(conn, path)
    page
  end
end
