defmodule ElxrBB.BoardTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board

  setup do
    {:ok, ada, board} = Board.create_user(Board.new(), %{username: "ada"})
    {:ok, forum, board} = Board.create_forum(board, %{name: "Elixir & OTP"})

    %{board: board, ada: ada, forum: forum}
  end

  test "changing a board leaves the original alone", %{board: before} do
    {:ok, _forum, later} = Board.create_forum(before, %{name: "Off topic"})

    assert length(Board.list_forums(before)) == 1
    assert length(Board.list_forums(later)) == 2
  end

  test "usernames are unique whatever their case", %{board: board} do
    assert Board.create_user(board, %{username: "ADA"}) ==
             {:error, [username: "has already been taken"]}
  end

  test "forum names are unique once they become slugs", %{board: board} do
    assert Board.create_forum(board, %{name: "elixir, otp!"}) ==
             {:error, [name: "has already been taken"]}
  end

  test "a board can be rebuilt from its changes", %{board: board, ada: ada, forum: forum} do
    {:ok, _topic, board} =
      Board.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "World"})

    {records, board} = Board.take_changes(board)
    {_events, board} = Board.take_events(board)

    assert length(records) == 4
    assert Board.from_records(records) == board
    assert Board.take_changes(board) == {[], board}
  end

  test "a board says what happened, in order", %{board: board, ada: ada, forum: forum} do
    {:ok, topic, board} =
      Board.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "World"})

    {:ok, reply, board} = Board.create_post(board, topic.id, ada.id, %{body: "Secret"})
    {:ok, _post, board} = Board.edit_post(board, reply.id, ada.id, %{body: "Still secret"})
    {:ok, _post, board} = Board.delete_post(board, reply.id, ada.id)
    {events, board} = Board.take_events(board)

    assert Enum.map(events, & &1.type) ==
             [:user_joined, :forum_created, :topic_started] ++
               [:reply_posted, :post_edited, :post_deleted]

    deleted = List.last(events)
    assert deleted.record.body == nil
    assert {deleted.actor_id, deleted.forum_id, deleted.topic_id} == {ada.id, forum.id, topic.id}
    assert Board.take_events(board) == {[], board}
  end

  describe "create_topic/4" do
    test "stores the topic with its opening post", %{board: board, ada: ada, forum: forum} do
      attrs = %{title: "Why processes?", body: "Because failure is local."}
      assert {:ok, topic, board} = Board.create_topic(board, forum.id, ada.id, attrs)

      assert topic.slug == "why-processes"
      assert [post] = Board.list_posts(board, topic.id)
      assert post.body == "Because failure is local."
      assert post.user_id == ada.id
      assert topic.last_post_id == post.id
      assert Board.fetch_topic(board, topic.id) == {:ok, topic}
    end

    test "refuses a topic with no opening post", %{board: board, ada: ada, forum: forum} do
      assert Board.create_topic(board, forum.id, ada.id, %{title: "Empty"}) ==
               {:error, [body: "is required"]}
    end

    test "needs a real forum and a real author", %{board: board, ada: ada, forum: forum} do
      attrs = %{title: "Hello", body: "World"}

      assert Board.create_topic(board, 999, ada.id, attrs) == {:error, {:not_found, :forum}}
      assert Board.create_topic(board, forum.id, 999, attrs) == {:error, {:not_found, :user}}
    end
  end

  describe "create_post/4" do
    setup %{board: board, ada: ada, forum: forum} do
      {:ok, first, board} =
        Board.create_topic(board, forum.id, ada.id, %{title: "First", body: "1"})

      {:ok, second, board} =
        Board.create_topic(board, forum.id, ada.id, %{title: "Second", body: "2"})

      %{board: board, first: first, second: second}
    end

    test "lists posts oldest first", %{board: board, ada: ada, first: topic} do
      {:ok, _post, board} = Board.create_post(board, topic.id, ada.id, %{body: "reply"})

      assert board |> Board.list_posts(topic.id) |> Enum.map(& &1.body) == ["1", "reply"]
    end

    test "moves the topic to the top of its forum", context do
      %{board: board, ada: ada, forum: forum, first: first, second: second} = context
      assert board |> Board.list_topics(forum.id) |> Enum.map(& &1.id) == [second.id, first.id]

      {:ok, _post, board} = Board.create_post(board, first.id, ada.id, %{body: "bump"})
      assert board |> Board.list_topics(forum.id) |> Enum.map(& &1.id) == [first.id, second.id]
    end

    test "needs a real topic and a real author", %{board: board, ada: ada, first: topic} do
      assert Board.create_post(board, 999, ada.id, %{body: "x"}) == {:error, {:not_found, :topic}}

      assert Board.create_post(board, topic.id, 999, %{body: "x"}) ==
               {:error, {:not_found, :user}}
    end
  end

  describe "threads, edits and deletion" do
    setup %{board: board, ada: ada, forum: forum} do
      {:ok, bob, board} = Board.create_user(board, %{username: "bob"})

      {:ok, topic, board} =
        Board.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "First"})

      {:ok, other, board} =
        Board.create_topic(board, forum.id, ada.id, %{title: "Other", body: "Elsewhere"})

      [post] = Board.list_posts(board, topic.id)
      %{board: board, bob: bob, topic: topic, other: other, post: post}
    end

    test "a reply can answer a post in the same topic only", context do
      %{board: board, bob: bob, topic: topic, other: other, post: post} = context
      attrs = %{body: "I agree", parent_id: post.id}

      assert {:ok, reply, _board} = Board.create_post(board, topic.id, bob.id, attrs)
      assert reply.parent_id == post.id

      assert Board.create_post(board, other.id, bob.id, attrs) ==
               {:error, [parent_id: "is not a post in this topic"]}
    end

    test "an author can edit the text and nothing else", context do
      %{board: board, ada: ada, topic: topic, post: post} = context
      attrs = %{body: "First!", user_id: 999, topic_id: 999, parent_id: 999}

      assert {:ok, edited, board} = Board.edit_post(board, post.id, ada.id, attrs)
      assert edited == %{post | body: "First!", edited_at: edited.edited_at}
      assert %DateTime{} = edited.edited_at
      assert Board.list_posts(board, topic.id) == [edited]

      assert Board.edit_post(board, post.id, ada.id, %{body: " "}) ==
               {:error, [body: "is required"]}
    end

    test "nobody can edit or delete another person's post", context do
      %{board: board, bob: bob, post: post} = context

      assert Board.edit_post(board, post.id, bob.id, %{body: "Ha"}) == {:error, :not_allowed}
      assert Board.delete_post(board, post.id, bob.id) == {:error, :not_allowed}
    end

    test "a deleted post keeps its place but not its text", context do
      %{board: board, ada: ada, bob: bob, topic: topic, post: post} = context

      {:ok, reply, board} =
        Board.create_post(board, topic.id, bob.id, %{body: "Why?", parent_id: post.id})

      assert {:ok, %{body: nil}, board} = Board.delete_post(board, post.id, ada.id)
      assert [%{body: nil, deleted_at: %DateTime{}}, ^reply] = Board.list_posts(board, topic.id)
      assert {:ok, %{body: nil}} = Board.fetch_post(board, post.id)
    end

    test "a deleted post cannot be edited, deleted again or answered", context do
      %{board: board, ada: ada, topic: topic, post: post} = context
      {:ok, _post, board} = Board.delete_post(board, post.id, ada.id)

      assert Board.edit_post(board, post.id, ada.id, %{body: "x"}) ==
               {:error, {:not_found, :post}}

      assert Board.delete_post(board, post.id, ada.id) == {:error, {:not_found, :post}}

      assert {:error, [parent_id: _]} =
               Board.create_post(board, topic.id, ada.id, %{body: "x", parent_id: post.id})
    end
  end

  test "the post count always equals the number of posts that are not deleted", context do
    %{board: board, ada: ada, forum: forum} = context

    {:ok, topic, board} =
      Board.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "First"})

    assert topic.post_count == 1

    # Post ten replies, and delete every third one.
    board =
      Enum.reduce(1..10, board, fn n, board ->
        {:ok, post, board} = Board.create_post(board, topic.id, ada.id, %{body: "Reply #{n}"})
        if rem(n, 3) == 0, do: elem(Board.delete_post(board, post.id, ada.id), 2), else: board
      end)

    {:ok, topic} = Board.fetch_topic(board, topic.id)

    assert topic.post_count ==
             Enum.count(Board.list_posts(board, topic.id), &(&1.deleted_at == nil))

    assert topic.post_count == 8
  end
end
