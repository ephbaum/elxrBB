defmodule ElxrBBWeb.WritingTest do
  use ElxrBBWeb.ConnCase, async: true

  alias ElxrBB.Board

  setup %{conn: conn} do
    n = System.unique_integer([:positive])
    {member, ada} = sign_in(conn, "ada#{n}")
    {:ok, bob} = Board.create_user(%{username: "bob#{n}"})
    {:ok, forum} = Board.create_forum(%{name: "Forum #{n}"})
    {:ok, topic} = Board.create_topic(forum.id, bob.id, %{title: "Topic #{n}", body: "By bob"})
    [post] = Board.list_posts(topic.id)

    %{member: member, ada: ada, bob: bob, forum: forum, topic: topic, post: post}
  end

  test "a member can start a topic", %{member: member, ada: ada, forum: forum} do
    {:ok, page, _html} = live(member, "/forums/#{forum.id}")

    html = page |> form("#write", topic: %{title: "Hi", body: "Hello"}) |> render_submit()
    assert html =~ "should be at least 3 character(s)"
    assert has_element?(page, "input[aria-invalid=true][aria-describedby=topic_title-errors]")
    assert has_element?(page, "textarea", "Hello")

    {:ok, _page, html} =
      page
      |> form("#write", topic: %{title: "Hi all", body: "Hello"})
      |> render_submit()
      |> follow_redirect(member)

    assert html =~ "Hi all"
    assert [%{user_id: author}, _topic] = Board.list_topics(forum.id)
    assert author == ada.id
  end

  test "a member can reply, edit and delete", context do
    %{member: member, ada: ada, bob: bob, topic: topic, post: post} = context
    {:ok, page, _html} = live(member, "/topics/#{topic.id}")

    page |> element("#post-#{post.id} button", "Reply") |> render_click()
    assert has_element?(page, "#write label", "Reply to #{bob.username}")
    page |> form("#write", post: %{body: "Hello bob"}) |> render_submit()

    [_, reply] = Board.list_posts(topic.id)
    assert {reply.parent_id, reply.user_id} == {post.id, ada.id}
    assert has_element?(page, ".threads .threads #post-#{reply.id}", "Hello bob")

    page |> element("#post-#{reply.id} button", "Edit") |> render_click()
    assert has_element?(page, "#write textarea", "Hello bob")
    page |> form("#write", post: %{body: "Hello, bob!"}) |> render_submit()
    assert has_element?(page, "#post-#{reply.id}", "Hello, bob!")
    assert has_element?(page, "#write label", "Reply to the topic")

    page |> element("#post-#{reply.id} button", "Delete") |> render_click()
    assert has_element?(page, "#post-#{reply.id}", "This post was deleted.")
  end

  test "what you typed stays while others post", context do
    %{member: member, bob: bob, topic: topic} = context
    {:ok, page, _html} = live(member, "/topics/#{topic.id}")
    [id] = field_id(page)
    page |> form("#write", post: %{body: "Half a sen"}) |> render_change()

    # A new id would be a new field, and the cursor would jump out of the old one.
    assert field_id(page) == [id]
    {:ok, _post} = Board.create_post(topic.id, bob.id, %{body: "Me first"})

    assert render(page) =~ "Me first"
    assert has_element?(page, "#write textarea", "Half a sen")
  end

  defp field_id(page) do
    page
    |> element("#write textarea")
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.attribute("id")
  end

  test "nobody can change another person's post", context do
    %{member: member, topic: topic, post: post} = context
    {:ok, page, _html} = live(member, "/topics/#{topic.id}")
    refute has_element?(page, "#post-#{post.id} button", "Edit")
    refute has_element?(page, "#post-#{post.id} button", "Delete")

    # The buttons are missing, but anyone can send the messages behind them.
    assert render_click(page, "delete", %{"id" => "#{post.id}"}) =~ "You cannot do that."
    render_click(page, "edit", %{"id" => "#{post.id}"})

    assert render_submit(page, "save", %{"post" => %{"body" => "Hacked"}}) =~
             "You cannot do that."

    assert {:ok, %{body: "By bob"}} = Board.fetch_post(post.id)
  end

  test "a visitor can read, and nothing else", context do
    %{conn: conn, forum: forum, topic: topic} = context

    for {path, event, params} <- [
          {"/topics/#{topic.id}", "save", %{"post" => %{"body" => "x"}}},
          {"/forums/#{forum.id}", "create", %{"topic" => %{"title" => "xxx", "body" => "x"}}}
        ] do
      {:ok, page, _html} = live(conn, path)
      refute has_element?(page, "#write")
      assert has_element?(page, "main a[href='/sign-in']", "Sign in")
      render_submit(page, event, params)
    end

    assert [%{post_count: 1}] = Board.list_topics(forum.id)
  end

  test "ten posts a minute are enough", %{member: member, topic: topic} do
    {:ok, page, _html} = live(member, "/topics/#{topic.id}")
    write = fn n -> page |> form("#write", post: %{body: "Post #{n}"}) |> render_submit() end

    # A new minute may begin on the way, and then 20 are allowed. 21 never are.
    for n <- 1..21, do: write.(n)
    assert has_element?(page, ".flash[role=alert]", "Not so fast")
    assert has_element?(page, "textarea", "Post 21")
  end
end
