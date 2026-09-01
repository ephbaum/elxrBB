defmodule ElxrBB.BoardTest do
  use ElxrBB.BoardCase

  alias ElxrBB.{Counters, PubSub}

  describe "create_user/1" do
    test "creates a member" do
      assert {:ok, user} = Board.create_user(%{username: "ada", email: "ada@example.com"})
      assert user.id
      assert user.username == "ada"
      assert user.role == :member
      assert user.inserted_at
    end

    test "requires a username" do
      assert {:error, errors} = Board.create_user(%{email: "nobody@example.com"})
      assert errors[:username] == "is required"
    end

    test "rejects usernames that would not survive a URL" do
      assert {:error, errors} = Board.create_user(%{username: "not a username"})
      assert errors[:username] =~ "letters, digits"
    end

    test "rejects usernames that are too short or too long" do
      assert {:error, [username: message]} = Board.create_user(%{username: "ab"})
      assert message =~ "at least 3"

      assert {:error, [username: message]} =
               Board.create_user(%{username: String.duplicate("a", 33)})

      assert message =~ "at most 32"
    end

    test "reports a taken username in the same shape as a validation error" do
      user_fixture(username: "ada")

      assert {:error, [username: "has already been taken"]} =
               Board.create_user(%{username: "ada"})
    end

    test "reports a taken email" do
      user_fixture(username: "ada", email: "ada@example.com")

      assert {:error, [email: "has already been taken"]} =
               Board.create_user(%{username: "grace", email: "ada@example.com"})
    end

    test "accepts string keys, as a form would send them" do
      assert {:ok, user} = Board.create_user(%{"username" => "hopper", "bio" => " hi "})
      assert user.username == "hopper"
      assert user.bio == "hi"
    end

    test "rejects an unknown role" do
      assert {:error, [role: "is invalid"]} = Board.create_user(%{username: "ada", role: :wizard})
    end
  end

  describe "lookups" do
    test "by id and by username" do
      user = user_fixture(username: "ada")

      assert {:ok, ^user} = Board.get_user(user.id)
      assert {:ok, ^user} = Board.get_user_by_username("ada")
      assert Board.get_user(999_999) == :error
      assert Board.get_user_by_username("nobody") == :error
    end
  end

  describe "create_forum/1" do
    test "creates a forum and derives its slug" do
      assert {:ok, forum} = Board.create_forum(%{name: "Elixir & OTP", description: "Talk shop"})
      assert forum.slug == "elixir-otp"
      assert forum.position == 0
      refute forum.locked?
    end

    test "requires a name" do
      assert {:error, [name: "is required"]} = Board.create_forum(%{description: "orphan"})
    end

    test "refuses a duplicate slug" do
      forum_fixture(name: "General")

      assert {:error, [slug: "has already been taken"]} = Board.create_forum(%{name: "General"})
    end

    test "an explicit slug wins over the derived one" do
      assert {:ok, forum} = Board.create_forum(%{name: "General", slug: "gen"})
      assert forum.slug == "gen"
    end

    test "list_forums/0 orders by position then id" do
      a = forum_fixture(name: "Second", position: 1)
      b = forum_fixture(name: "First", position: 0)

      assert Enum.map(Board.list_forums(), & &1.id) == [b.id, a.id]
    end

    test "fetches by slug" do
      forum = forum_fixture(name: "Announcements")

      assert {:ok, ^forum} = Board.get_forum_by_slug("announcements")
      assert Board.get_forum_by_slug("nope") == :error
    end
  end

  describe "create_topic/1" do
    test "creates the topic and its opening post together" do
      forum = forum_fixture()
      user = user_fixture()

      assert {:ok, topic, post} =
               Board.create_topic(%{
                 forum_id: forum.id,
                 user_id: user.id,
                 title: "Why processes?",
                 body: "Because failure is local."
               })

      assert topic.slug == "why-processes"
      assert topic.last_post_id == post.id
      assert topic.last_post_at == post.inserted_at
      assert post.topic_id == topic.id
      assert post.user_id == user.id
      refute topic.pinned?
      refute topic.locked?
    end

    test "a rejected body leaves no empty topic behind" do
      forum = forum_fixture()
      user = user_fixture()

      assert {:error, [body: "is required"]} =
               Board.create_topic(%{
                 forum_id: forum.id,
                 user_id: user.id,
                 title: "No body here",
                 body: ""
               })

      assert Board.list_topics(forum.id) == []
    end

    test "requires a title of a sensible length" do
      forum = forum_fixture()
      user = user_fixture()

      assert {:error, [title: message]} =
               Board.create_topic(%{forum_id: forum.id, user_id: user.id, title: "hi", body: "x"})

      assert message =~ "at least 3"
    end

    test "refuses an unknown forum" do
      user = user_fixture()

      assert {:error, :not_found} =
               Board.create_topic(%{
                 forum_id: 999_999,
                 user_id: user.id,
                 title: "Hello",
                 body: "x"
               })
    end

    test "refuses a locked forum" do
      forum = forum_fixture(locked?: true)
      user = user_fixture()

      assert {:error, :locked} =
               Board.create_topic(%{
                 forum_id: forum.id,
                 user_id: user.id,
                 title: "Hello",
                 body: "x"
               })
    end
  end

  describe "create_post/1" do
    setup do
      {topic, post} = topic_fixture()
      {:ok, topic: topic, opening_post: post, user: user_fixture()}
    end

    test "adds a reply and moves the topic to the top", %{topic: topic, user: user} do
      before = Board.get_topic(topic.id) |> elem(1)

      assert {:ok, post} =
               Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "Agreed."})

      assert {:ok, updated} = Board.get_topic(topic.id)
      assert updated.last_post_id == post.id
      assert DateTime.compare(updated.last_post_at, before.last_post_at) in [:gt, :eq]
    end

    test "threads under a parent post", %{topic: topic, opening_post: parent, user: user} do
      assert {:ok, post} =
               Board.create_post(%{
                 topic_id: topic.id,
                 user_id: user.id,
                 body: "Replying to you",
                 parent_id: parent.id
               })

      assert post.parent_id == parent.id
    end

    test "refuses a parent from a different topic", %{topic: topic, user: user} do
      {_other_topic, other_post} = topic_fixture()

      assert {:error, [parent_id: message]} =
               Board.create_post(%{
                 topic_id: topic.id,
                 user_id: user.id,
                 body: "Cross-thread",
                 parent_id: other_post.id
               })

      assert message =~ "same topic"
    end

    test "refuses an empty body", %{topic: topic, user: user} do
      assert {:error, [body: "is required"]} =
               Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "   "})
    end

    test "refuses an unknown topic", %{user: user} do
      assert {:error, :not_found} =
               Board.create_post(%{topic_id: 999_999, user_id: user.id, body: "hello"})
    end

    test "refuses a locked topic", %{topic: topic, user: user} do
      {:ok, _topic} = Board.set_topic_locked(topic.id, true)

      assert {:error, :locked} =
               Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "sneaking in"})
    end

    test "list_posts/2 returns them oldest first", %{
      topic: topic,
      opening_post: first,
      user: user
    } do
      {:ok, second} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "two"})
      {:ok, third} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "three"})

      assert Enum.map(Board.list_posts(topic.id), & &1.id) == [first.id, second.id, third.id]
    end

    test "list_posts/2 paginates", %{topic: topic, user: user} do
      for n <- 1..5, do: Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "#{n}"})

      # Offset 2 skips the opening post and the first reply.
      page = Board.list_posts(topic.id, limit: 2, offset: 2)

      assert length(page) == 2
      assert Enum.map(page, & &1.body) == ["2", "3"]
    end
  end

  describe "edit_post/2 and delete_post/1" do
    setup do
      {topic, post} = topic_fixture()
      {:ok, topic: topic, post: post}
    end

    test "editing rewrites the body and stamps edited_at", %{post: post} do
      assert {:ok, edited} = Board.edit_post(post.id, "  Actually, no.  ")
      assert edited.body == "Actually, no."
      assert edited.edited_at
    end

    test "editing rejects an empty body", %{post: post} do
      assert {:error, [body: "is required"]} = Board.edit_post(post.id, "")
    end

    test "editing an unknown post" do
      assert Board.edit_post(999_999, "hello") == {:error, :not_found}
    end

    test "deleting is soft and keeps the row", %{topic: topic, post: post} do
      assert {:ok, deleted} = Board.delete_post(post.id)
      assert deleted.deleted_at

      assert Board.list_posts(topic.id) == []
      assert [^deleted] = Board.list_posts(topic.id, include_deleted: true)
    end

    test "deleting twice is idempotent", %{post: post} do
      {:ok, first} = Board.delete_post(post.id)
      {:ok, second} = Board.delete_post(post.id)

      assert first.deleted_at == second.deleted_at
    end

    test "deleting an unknown post" do
      assert Board.delete_post(999_999) == {:error, :not_found}
    end
  end

  describe "moderation" do
    test "locking and unlocking a topic" do
      {topic, _post} = topic_fixture()

      assert {:ok, locked} = Board.set_topic_locked(topic.id, true)
      assert locked.locked?

      assert {:ok, unlocked} = Board.set_topic_locked(topic.id, false)
      refute unlocked.locked?
    end

    test "pinning floats a topic above the rest" do
      forum = forum_fixture()
      {old, _} = topic_fixture(forum: forum, title: "Old news")
      {new, _} = topic_fixture(forum: forum, title: "Fresh news")

      assert Enum.map(Board.list_topics(forum.id), & &1.id) == [new.id, old.id]

      {:ok, _pinned} = Board.set_topic_pinned(old.id, true)

      assert Enum.map(Board.list_topics(forum.id), & &1.id) == [old.id, new.id]
    end

    test "moderating an unknown topic" do
      assert Board.set_topic_locked(999_999, true) == {:error, :not_found}
    end
  end

  describe "listing topics" do
    test "most recently posted in comes first" do
      forum = forum_fixture()
      {first, _} = topic_fixture(forum: forum)
      {second, _} = topic_fixture(forum: forum)
      user = user_fixture()

      assert Enum.map(Board.list_topics(forum.id), & &1.id) == [second.id, first.id]

      {:ok, _post} = Board.create_post(%{topic_id: first.id, user_id: user.id, body: "bump"})

      assert Enum.map(Board.list_topics(forum.id), & &1.id) == [first.id, second.id]
    end

    test "topics from other forums are not included" do
      forum = forum_fixture()
      other = forum_fixture()
      {mine, _} = topic_fixture(forum: forum)
      topic_fixture(forum: other)

      assert Enum.map(Board.list_topics(forum.id), & &1.id) == [mine.id]
    end

    test "paginates" do
      forum = forum_fixture()
      for _ <- 1..5, do: topic_fixture(forum: forum)

      assert length(Board.list_topics(forum.id, limit: 2)) == 2
      assert length(Board.list_topics(forum.id, limit: 2, offset: 4)) == 1
    end
  end

  describe "counters" do
    test "creating a topic counts it against the forum" do
      forum = forum_fixture()
      topic_fixture(forum: forum)
      topic_fixture(forum: forum)

      assert Board.forum_topic_count(forum.id) == 2
      assert Board.forum_post_count(forum.id) == 2
    end

    test "posts count against the topic, the forum and the author" do
      forum = forum_fixture()
      user = user_fixture()
      {topic, _post} = topic_fixture(forum: forum, user: user)

      {:ok, _} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "again"})

      assert Board.topic_post_count(topic.id) == 2
      assert Board.forum_post_count(forum.id) == 2
      assert Board.user_post_count(user.id) == 2
    end

    test "soft-deleting a post decrements the counts" do
      forum = forum_fixture()
      user = user_fixture()
      {topic, _} = topic_fixture(forum: forum, user: user)
      {:ok, post} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "oops"})

      {:ok, _} = Board.delete_post(post.id)

      assert Board.topic_post_count(topic.id) == 1
      assert Board.forum_post_count(forum.id) == 1
      assert Board.user_post_count(user.id) == 1
    end

    test "views are counted without touching the store" do
      {topic, _post} = topic_fixture()

      assert Board.topic_view_count(topic.id) == 0
      assert Board.view_topic(topic.id) == 1
      assert Board.view_topic(topic.id) == 2
      assert Board.topic_view_count(topic.id) == 2

      # Still correct after the deltas have been handed to storage.
      Counters.flush()
      assert Board.topic_view_count(topic.id) == 2
    end

    test "concurrent views are not lost" do
      {topic, _post} = topic_fixture()

      1..40
      |> Enum.map(fn _ ->
        Task.async(fn -> Enum.each(1..100, fn _ -> Board.view_topic(topic.id) end) end)
      end)
      |> Task.await_many(:timer.seconds(30))

      assert Board.topic_view_count(topic.id) == 4_000
    end
  end

  describe "events" do
    test "a new topic is announced on its forum" do
      forum = forum_fixture()
      Board.subscribe_to_forum(forum.id)

      {topic, _post} = topic_fixture(forum: forum)

      assert_receive {:topic_created, announced}
      assert announced.id == topic.id
    end

    test "a reply is announced on its topic and bumps the forum listing" do
      forum = forum_fixture()
      {topic, _post} = topic_fixture(forum: forum)
      user = user_fixture()

      Board.subscribe_to_topic(topic.id)
      Board.subscribe_to_forum(forum.id)

      {:ok, post} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "hi"})

      assert_receive {:post_created, ^post}
      assert_receive {:topic_updated, updated}
      assert updated.last_post_id == post.id
    end

    test "edits and deletions are announced" do
      {topic, post} = topic_fixture()
      Board.subscribe_to_topic(topic.id)

      {:ok, edited} = Board.edit_post(post.id, "revised")
      assert_receive {:post_updated, ^edited}

      {:ok, deleted} = Board.delete_post(post.id)
      assert_receive {:post_deleted, ^deleted}
    end

    test "moderation is announced on the forum" do
      forum = forum_fixture()
      {topic, _post} = topic_fixture(forum: forum)
      Board.subscribe_to_forum(forum.id)

      {:ok, _} = Board.set_topic_pinned(topic.id, true)

      assert_receive {:topic_updated, %{pinned?: true}}
    end

    test "events for one topic do not reach another topic's subscribers" do
      {topic, _post} = topic_fixture()
      {other, _post} = topic_fixture()
      user = user_fixture()

      Board.subscribe_to_topic(other.id)
      {:ok, _post} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "hi"})

      refute_receive {:post_created, _}, 50
    end

    test "a subscriber gets the record, not just an id, so it need not re-query" do
      forum = forum_fixture()
      Board.subscribe_to_forum(forum.id)
      topic_fixture(forum: forum, title: "Full fat events")

      assert_receive {:topic_created, %ElxrBB.Board.Topic{title: "Full fat events"}}
    end
  end

  describe "concurrency" do
    test "simultaneous replies to one topic all land, and last_post_id is one of them" do
      {topic, _post} = topic_fixture()
      user = user_fixture()

      posts =
        1..50
        |> Enum.map(fn n ->
          Task.async(fn ->
            Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "reply #{n}"})
          end)
        end)
        |> Task.await_many(:timer.seconds(30))

      assert Enum.all?(posts, &match?({:ok, _}, &1))
      ids = Enum.map(posts, fn {:ok, post} -> post.id end)

      # Every reply is stored exactly once, and no id was handed out twice.
      assert length(Enum.uniq(ids)) == 50
      assert length(Board.list_posts(topic.id)) == 51

      {:ok, topic} = Board.get_topic(topic.id)
      assert topic.last_post_id in ids
    end

    test "simultaneous registrations cannot both take a username" do
      results =
        1..20
        |> Enum.map(fn _ -> Task.async(fn -> Board.create_user(%{username: "contested"}) end) end)
        |> Task.await_many(:timer.seconds(30))

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &match?({:error, [username: _]}, &1)) == 19
    end
  end

  describe "reading a topic under load" do
    test "readers see posts appear while the topic is being written to" do
      {topic, _post} = topic_fixture()
      user = user_fixture()
      Board.subscribe_to_topic(topic.id)

      writer =
        Task.async(fn ->
          for n <- 1..20 do
            {:ok, _} = Board.create_post(%{topic_id: topic.id, user_id: user.id, body: "#{n}"})
          end
        end)

      # Reads run in the caller and never queue behind the writer.
      readers =
        for _ <- 1..10 do
          Task.async(fn ->
            for _ <- 1..20, do: Board.list_posts(topic.id, limit: 5)
            :done
          end)
        end

      Task.await(writer, :timer.seconds(30))
      assert Enum.all?(Task.await_many(readers, :timer.seconds(30)), &(&1 == :done))

      for _ <- 1..20, do: assert_receive({:post_created, _})
      assert length(Board.list_posts(topic.id)) == 21
    end
  end

  describe "pubsub topics" do
    test "are distinct per record" do
      assert Board.forum_topic(1) != Board.forum_topic(2)
      refute PubSub.subscribed?(Board.topic_topic(1))
    end

    # The tuple tags are what stop a forum and a topic that happen to share an
    # id from delivering each other's events. Asserting the two tuples differ
    # would be a tautology -- the compiler's type checker says so, because they
    # are disjoint types -- so subscribe to one and broadcast on the other.
    test "a forum and a topic with the same id do not collide" do
      id = System.unique_integer([:positive])
      Board.subscribe_to_forum(id)

      PubSub.broadcast(Board.topic_topic(id), {:post_created, :wrong_inbox})

      refute_receive {:post_created, :wrong_inbox}, 50
    end
  end
end
