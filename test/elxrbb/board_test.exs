defmodule ElxrBB.BoardTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.Board

  setup do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, bob} = Board.create_user(%{username: "bob"})
    {:ok, forum} = Board.create_forum(%{name: "Elixir & OTP"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
    [post] = Board.list_posts(topic.id)

    %{ada: ada, bob: bob, forum: forum, topic: topic, post: post}
  end

  test "usernames are unique whatever their case" do
    assert errors_on(Board.create_user(%{username: "ADA"})) ==
             %{username: ["has already been taken"]}
  end

  test "forum names are unique once they become slugs" do
    assert errors_on(Board.create_forum(%{name: "elixir, otp!"})) ==
             %{name: ["has already been taken"]}
  end

  describe "create_topic/3" do
    test "saves the topic with its opening post", %{ada: ada, topic: topic, post: post} do
      assert {:ok, saved} = Board.fetch_topic(topic.id)

      assert {saved.slug, saved.user_id} == {"hello", ada.id}
      assert {saved.post_count, saved.last_post_id} == {1, post.id}
      assert {topic.post_count, topic.last_post_id} == {1, post.id}
      assert {post.body, post.user.username} == {"First", "ada"}
    end

    test "saves nothing without an opening post", %{ada: ada, forum: forum} do
      result = Board.create_topic(forum.id, ada.id, %{title: "Empty"})

      assert errors_on(result) == %{body: ["can't be blank"]}
      assert length(Board.list_topics(forum.id)) == 1
    end

    test "needs a real forum and a real author", %{ada: ada, forum: forum} do
      attrs = %{title: "Hello", body: "World"}

      assert Board.create_topic(0, ada.id, attrs) == {:error, {:not_found, :forum}}
      assert Board.create_topic(forum.id, 0, attrs) == {:error, {:not_found, :user}}
    end
  end

  describe "create_post/3" do
    test "lists posts oldest first", %{ada: ada, topic: topic} do
      {:ok, _post} = Board.create_post(topic.id, ada.id, %{body: "Second"})

      assert topic.id |> Board.list_posts() |> Enum.map(& &1.body) == ["First", "Second"]
    end

    test "moves the topic to the top of its forum", %{ada: ada, forum: forum, topic: first} do
      {:ok, second} = Board.create_topic(forum.id, ada.id, %{title: "Second", body: "2"})
      assert forum.id |> Board.list_topics() |> Enum.map(& &1.id) == [second.id, first.id]

      {:ok, _post} = Board.create_post(first.id, ada.id, %{body: "bump"})
      assert forum.id |> Board.list_topics() |> Enum.map(& &1.id) == [first.id, second.id]
    end

    test "needs a real topic and a real author", %{ada: ada, topic: topic} do
      assert Board.create_post(0, ada.id, %{body: "x"}) == {:error, {:not_found, :topic}}
      assert Board.create_post(topic.id, 0, %{body: "x"}) == {:error, {:not_found, :user}}
    end

    test "can answer a post in the same topic only", context do
      %{bob: bob, forum: forum, topic: topic, post: post} = context
      {:ok, other} = Board.create_topic(forum.id, bob.id, %{title: "Other", body: "Elsewhere"})
      attrs = %{body: "I agree", parent_id: post.id}

      assert {:ok, reply} = Board.create_post(topic.id, bob.id, attrs)
      assert reply.parent_id == post.id

      assert errors_on(Board.create_post(other.id, bob.id, attrs)) ==
               %{parent_id: ["is not a post in this topic"]}
    end
  end

  describe "edit_post/3 and delete_post/2" do
    test "an author can edit the text and nothing else", %{ada: ada, topic: topic, post: post} do
      attrs = %{body: "First!", user_id: 0, topic_id: 0, parent_id: post.id}
      assert {:ok, _post} = Board.edit_post(post.id, ada.id, attrs)

      assert [edited] = Board.list_posts(topic.id)
      assert %DateTime{} = edited.edited_at
      assert {edited.body, edited.user_id, edited.parent_id} == {"First!", ada.id, nil}

      assert errors_on(Board.edit_post(post.id, ada.id, %{body: " "})) ==
               %{body: ["can't be blank"]}
    end

    test "nobody can edit or delete another person's post", %{bob: bob, post: post} do
      assert Board.edit_post(post.id, bob.id, %{body: "Ha"}) == {:error, :not_allowed}
      assert Board.delete_post(post.id, bob.id) == {:error, :not_allowed}
    end

    test "a deleted post keeps its place but not its text", context do
      %{ada: ada, bob: bob, topic: topic, post: post} = context
      {:ok, _reply} = Board.create_post(topic.id, bob.id, %{body: "Why?", parent_id: post.id})

      assert {:ok, %{body: nil}} = Board.delete_post(post.id, ada.id)
      assert [%{body: nil, deleted_at: %DateTime{}}, %{body: "Why?"}] = Board.list_posts(topic.id)
      assert {:ok, %{body: nil}} = Board.fetch_post(post.id)
    end

    test "a deleted post cannot be edited, deleted again or answered", context do
      %{ada: ada, topic: topic, post: post} = context
      {:ok, _post} = Board.delete_post(post.id, ada.id)

      assert Board.edit_post(post.id, ada.id, %{body: "x"}) == {:error, {:not_found, :post}}
      assert Board.delete_post(post.id, ada.id) == {:error, {:not_found, :post}}

      assert %{parent_id: [_message]} =
               errors_on(Board.create_post(topic.id, ada.id, %{body: "x", parent_id: post.id}))
    end
  end

  test "the post count always equals the number of posts that are not deleted", context do
    %{ada: ada, topic: topic} = context

    # Post ten replies, and delete every third one.
    for n <- 1..10 do
      {:ok, post} = Board.create_post(topic.id, ada.id, %{body: "Reply #{n}"})
      if rem(n, 3) == 0, do: {:ok, _post} = Board.delete_post(post.id, ada.id)
    end

    {:ok, topic} = Board.fetch_topic(topic.id)
    assert topic.post_count == Enum.count(Board.list_posts(topic.id), &(&1.deleted_at == nil))
    assert topic.post_count == 8
  end
end
