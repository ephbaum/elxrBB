defmodule ElxrBBWeb.PagingTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.Board

  setup %{conn: conn} do
    n = System.unique_integer([:positive])
    {member, ada} = sign_in(conn, "ada#{n}")
    {:ok, forum} = Board.create_forum(%{name: "Long #{n}"})
    attrs = %{title: "Long topic", body: "The start"}
    {:ok, topic} = Board.create_topic(forum.id, ada.id, attrs)

    for n <- 1..50 do
      {:ok, _} = Board.create_post(topic.id, ada.id, %{body: "Reply #{n}"})
    end

    %{member: member, ada: ada, forum: forum, topic: topic}
  end

  test "links lead through a long topic and back", %{conn: conn, topic: topic} do
    {:ok, page, html} = live(conn, "/topics/#{topic.id}")
    assert html =~ "The start"
    refute html =~ "Reply 50"
    refute has_element?(page, "a", "Earlier posts")

    html = page |> element("a", "Later posts") |> render_click()
    assert html =~ "Reply 50"
    refute html =~ "The start"
    refute has_element?(page, "a", "Later posts")

    assert page |> element("a", "Earlier posts") |> render_click() =~ "The start"
  end

  test "you are taken to your own reply", %{member: member, topic: topic} do
    {:ok, page, _html} = live(member, "/topics/#{topic.id}")
    page |> form("#write", post: %{body: "At the end"}) |> render_submit()

    assert_patch(page)
    assert has_element?(page, "article", "At the end")
  end

  test "a page that starts inside a thread says what it answers", context do
    %{conn: conn, ada: ada, topic: topic} = context
    parent = topic.last_post_id
    attrs = %{body: "Late answer", parent_id: parent}
    {:ok, post} = Board.create_post(topic.id, ada.id, attrs)

    {:ok, page, _html} = live(conn, "/topics/#{topic.id}?from=#{post.id}")
    page |> element("#post-#{post.id} a", "answers an earlier post") |> render_click()
    assert has_element?(page, ".threads .threads #post-#{post.id}")
    refute has_element?(page, "#post-#{post.id} a", "answers an earlier post")
  end

  test "a forum has pages too", %{conn: conn, ada: ada, forum: forum} do
    for n <- 1..30 do
      attrs = %{title: "Topic #{n}", body: "Text"}
      {:ok, _} = Board.create_topic(forum.id, ada.id, attrs)
    end

    {:ok, page, html} = live(conn, "/forums/#{forum.id}")
    refute html =~ "Long topic"
    assert page |> element("a", "Older topics") |> render_click() =~ "Long topic"
    refute page |> element("a", "Newest topics") |> render_click() =~ "Long topic"
  end

  test "search shows what was found, and never as HTML", context do
    %{conn: conn, ada: ada, topic: topic} = context
    attrs = %{body: "1 < 2 &amp; gadgets"}
    {:ok, post} = Board.create_post(topic.id, ada.id, attrs)

    {:ok, page, html} = live(conn, "/search?q=gadget")
    assert has_element?(page, "#found-#{post.id} mark", "gadgets")
    assert html =~ "1 &lt; 2 &amp;amp; "

    assert conn |> get("/search?q=nowhere") |> html_response(200) =~ "Nothing was found"
    refute conn |> get("/search") |> html_response(200) =~ "Nothing"

    {:ok, page, _html} = live(conn, "/search?q=reply")
    assert has_element?(page, "li", "Reply 50")
    assert page |> element("a", "Older posts") |> render_click() =~ "30"
  end

  test "nobody can keep the database busy with searches", %{conn: conn} do
    # A new minute may begin on the way. Each one allows 60.
    pages = for _ <- 1..121, do: conn |> get("/search?q=nowhere") |> html_response(200)

    assert hd(pages) =~ "Nothing was found"
    refused = Enum.find(pages, &(&1 =~ "Too many searches"))
    assert refused
    refute refused =~ "Nothing"
    refute conn |> get("/search") |> html_response(200) =~ "Too many searches"
  end

  test "strange addresses get an answer", %{conn: conn, topic: topic} do
    assert conn |> get("/topics/#{topic.id}?from=999999") |> html_response(200) =~ "The start"
    assert conn |> get("/search?q[]=x") |> html_response(200)
    assert_error_sent 404, fn -> get(conn, "/topics/#{topic.id}?from=x") end
    assert_error_sent 404, fn -> get(conn, "/topics/#{topic.id}?from[]=1") end
  end
end
