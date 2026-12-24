defmodule ElxrBBWeb.PagesTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.Board.{Server, Views}

  # The pages show the application's own board, which these tests share. Each test
  # makes its own forum, with names that no other test uses.
  setup do
    n = System.unique_integer([:positive])
    {:ok, ada} = Server.create_user(:board, %{username: "ada#{n}"})

    {:ok, forum} =
      Server.create_forum(:board, %{name: "Forum #{n}", description: "All about #{n}"})

    {:ok, topic} =
      Server.create_topic(:board, forum.id, ada.id, %{title: "Topic #{n}", body: "First post"})

    %{ada: ada, forum: forum, topic: topic}
  end

  test "a visitor can go from the front page to a topic", context do
    %{conn: conn, forum: forum, topic: topic} = context
    {:ok, front, _html} = live(conn, "/")

    {:ok, page, html} =
      front |> element("a", forum.name) |> render_click() |> follow_redirect(conn)

    assert html =~ forum.description

    {:ok, _page, html} =
      page |> element("a", topic.title) |> render_click() |> follow_redirect(conn)

    assert html =~ "First post"
  end

  test "a forum opens on the front page while you look at it", %{conn: conn} do
    {:ok, front, _html} = live(conn, "/")
    name = "Brand new #{System.unique_integer([:positive])}"
    {:ok, _forum} = Server.create_forum(:board, %{name: name})

    assert has_element?(front, "h2 a", name)
    assert has_element?(front, "li", "The forum “#{name}” opened")
  end

  test "a reply appears on the topic and forum pages without a reload", context do
    %{conn: conn, ada: ada, forum: forum, topic: topic} = context
    {:ok, topic_page, _html} = live(conn, "/topics/#{topic.id}")
    {:ok, forum_page, _html} = live(conn, "/forums/#{forum.id}")
    assert has_element?(forum_page, "#topic-#{topic.id}", "1 post ")

    [first] = Server.list_posts(:board, topic.id)
    attrs = %{body: "A reply", parent_id: first.id}
    {:ok, reply} = Server.create_post(:board, topic.id, ada.id, attrs)

    assert has_element?(topic_page, ".threads .threads #post-#{reply.id}", "A reply")
    assert has_element?(topic_page, "[role=status]", "#{ada.username} replied")
    assert has_element?(forum_page, "#topic-#{topic.id}", "2 posts")
  end

  test "a deleted post leaves a placeholder", %{conn: conn, ada: ada, topic: topic} do
    {:ok, page, _html} = live(conn, "/topics/#{topic.id}")
    [post] = Server.list_posts(:board, topic.id)
    {:ok, _post} = Server.delete_post(:board, post.id, ada.id)

    assert has_element?(page, "#post-#{post.id}", "This post was deleted.")
    refute render(page) =~ "First post"
  end

  test "what people write is shown as text, not run as HTML", context do
    %{conn: conn, ada: ada, topic: topic} = context
    {:ok, _} = Server.create_post(:board, topic.id, ada.id, %{body: "<script>alert(1)</script>"})

    html = conn |> get("/topics/#{topic.id}") |> html_response(200)
    assert html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    refute html =~ "<script>alert"
  end

  test "readers are counted while their page is open", %{conn: conn, topic: topic} do
    {:ok, first, _html} = live(conn, "/topics/#{topic.id}")
    assert has_element?(first, "#readers", "1 reading")

    {:ok, second, _html} = live(conn, "/topics/#{topic.id}")
    assert has_element?(first, "#readers", "2 reading")

    watch = ElxrBB.Presence.watch()
    GenServer.stop(second.pid)
    place = {:topic, topic.id}
    assert_receive {^watch, :leave, {:board, ^place, nil}, _pids}
    assert has_element?(first, "#readers", "1 reading")
  end

  test "a visit is one view, although the page is rendered twice", context do
    %{conn: conn, topic: topic} = context
    {:ok, _page, _html} = live(conn, "/topics/#{topic.id}")
    Views.flush()

    assert {:ok, %{view_count: 1}} = Server.fetch_topic(:board, topic.id)
  end

  test "the address works with any slug, and links use the right one", context do
    %{conn: conn, forum: forum, topic: topic} = context
    assert conn |> get("/topics/#{topic.id}-old-title") |> html_response(200)

    html = conn |> get("/forums/#{forum.id}") |> html_response(200)
    assert html =~ ~s(href="/topics/#{topic.id}-#{topic.slug}")
  end

  test "an address that leads nowhere is a 404", %{conn: conn} do
    for path <- ["/topics/999999", "/topics/hello", "/forums/-1", "/forums/1x"] do
      {404, _headers, body} = assert_error_sent(404, fn -> get(conn, path) end)
      assert body =~ "Not Found"
    end

    assert conn |> get("/nothing") |> html_response(404) =~ "Not Found"
  end
end
