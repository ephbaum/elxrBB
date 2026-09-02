defmodule ElxrBB.ForumsTest do
  use ElxrBB.DataCase, async: true

  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums
  alias ElxrBB.Forums.{Forum, Reply, Topic}

  describe "forums" do
    @invalid_attrs %{name: nil, description: nil}

    test "list_forums/0 returns forums alphabetically with topic counts" do
      zeta = forum_fixture(name: "Zeta")
      alpha = forum_fixture(name: "Alpha")
      topic_fixture(forum: alpha)
      topic_fixture(forum: alpha)

      assert [%Forum{name: "Alpha", topics_count: 2}, %Forum{name: "Zeta", topics_count: 0}] =
               Forums.list_forums()

      assert Enum.map(Forums.list_forums(), & &1.id) == [alpha.id, zeta.id]
    end

    test "get_forum!/1 returns the forum with the given id" do
      forum = forum_fixture()
      assert Forums.get_forum!(forum.id).id == forum.id
    end

    test "create_forum/1 with valid data creates a forum" do
      assert {:ok, %Forum{} = forum} =
               Forums.create_forum(%{name: "  Elixir  ", description: "Talk about Elixir"})

      assert forum.name == "Elixir"
      assert forum.description == "Talk about Elixir"
    end

    test "create_forum/1 with invalid data returns an error changeset" do
      assert {:error, %Ecto.Changeset{}} = Forums.create_forum(@invalid_attrs)
    end

    test "create_forum/1 rejects a duplicate name, ignoring case" do
      forum = forum_fixture()

      assert {:error, changeset} =
               Forums.create_forum(%{name: String.upcase(forum.name), description: "dupe"})

      assert "has already been taken" in errors_on(changeset).name
    end

    test "update_forum/2 with valid data updates the forum" do
      forum = forum_fixture()

      assert {:ok, %Forum{name: "Renamed"}} = Forums.update_forum(forum, %{name: "Renamed"})
    end

    test "update_forum/2 with invalid data returns an error changeset" do
      forum = forum_fixture()

      assert {:error, %Ecto.Changeset{}} = Forums.update_forum(forum, @invalid_attrs)
      assert Forums.get_forum!(forum.id).name == forum.name
    end

    test "delete_forum/1 deletes the forum and everything inside it" do
      forum = forum_fixture()
      topic = topic_fixture(forum: forum)
      reply = reply_fixture(topic: topic)

      assert {:ok, %Forum{}} = Forums.delete_forum(forum)
      assert_raise Ecto.NoResultsError, fn -> Forums.get_forum!(forum.id) end
      assert_raise Ecto.NoResultsError, fn -> Forums.get_topic!(topic.id) end
      assert_raise Ecto.NoResultsError, fn -> Forums.get_reply!(reply.id) end
    end

    test "change_forum/1 returns a forum changeset" do
      assert %Ecto.Changeset{} = Forums.change_forum(forum_fixture())
    end
  end

  describe "topics" do
    test "create_topic/3 records the forum and the author" do
      forum = forum_fixture()
      user = user_fixture()

      assert {:ok, %Topic{} = topic} =
               Forums.create_topic(forum, user, %{title: "  Hello  ", body: "World"})

      assert topic.title == "Hello"
      assert topic.forum_id == forum.id
      assert topic.user_id == user.id
      assert topic.user.username == user.username
    end

    test "create_topic/3 with invalid data returns an error changeset" do
      assert {:error, %Ecto.Changeset{}} =
               Forums.create_topic(forum_fixture(), user_fixture(), %{title: "", body: ""})
    end

    test "list_topics/1 only returns the given forum's topics" do
      forum = forum_fixture()
      mine = topic_fixture(forum: forum)
      _theirs = topic_fixture()

      assert Enum.map(Forums.list_topics(forum), & &1.id) == [mine.id]
    end

    test "list_topics/1 counts replies and orders by most recent activity" do
      forum = forum_fixture()
      quiet = topic_fixture(forum: forum, title: "Quiet")
      busy = topic_fixture(forum: forum, title: "Busy")
      reply_fixture(topic: busy)
      reply_fixture(topic: busy)

      assert [%Topic{title: "Busy", replies_count: 2}, %Topic{title: "Quiet", replies_count: 0}] =
               Forums.list_topics(forum)

      assert Enum.map(Forums.list_topics(forum), & &1.id) == [busy.id, quiet.id]
    end

    test "list_topics/1 falls back to the topic's own timestamp when there are no replies" do
      forum = forum_fixture()
      topic = topic_fixture(forum: forum)

      assert [%Topic{last_posted_at: last_posted_at}] = Forums.list_topics(forum)
      assert last_posted_at == topic.inserted_at
    end

    test "list_recent_topics/1 spans forums and honours the limit" do
      topic_fixture()
      newest = topic_fixture()

      assert [%Topic{} = topic] = Forums.list_recent_topics(1)
      assert topic.id == newest.id
      assert topic.forum.id == newest.forum_id
    end

    test "get_topic!/1 preloads the forum and the author" do
      topic = topic_fixture()
      loaded = Forums.get_topic!(topic.id)

      assert loaded.forum.id == topic.forum_id
      assert loaded.user.id == topic.user_id
    end

    test "update_topic/2 updates the topic" do
      topic = topic_fixture()

      assert {:ok, %Topic{title: "Renamed"}} = Forums.update_topic(topic, %{title: "Renamed"})
    end

    test "delete_topic/1 deletes the topic and its replies" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)

      assert {:ok, %Topic{}} = Forums.delete_topic(topic)
      assert_raise Ecto.NoResultsError, fn -> Forums.get_topic!(topic.id) end
      assert_raise Ecto.NoResultsError, fn -> Forums.get_reply!(reply.id) end
    end

    test "topic_owner?/2 is true only for the author" do
      author = user_fixture()
      topic = topic_fixture(user: author)

      assert Forums.topic_owner?(topic, author)
      refute Forums.topic_owner?(topic, user_fixture())
      refute Forums.topic_owner?(topic, nil)
    end
  end

  describe "replies" do
    test "create_reply/3 records the topic and the author" do
      topic = topic_fixture()
      user = user_fixture()

      assert {:ok, %Reply{} = reply} = Forums.create_reply(topic, user, %{body: "Nice topic"})

      assert reply.topic_id == topic.id
      assert reply.user_id == user.id
      assert reply.user.username == user.username
    end

    test "create_reply/3 with invalid data returns an error changeset" do
      assert {:error, %Ecto.Changeset{}} =
               Forums.create_reply(topic_fixture(), user_fixture(), %{body: ""})
    end

    test "list_replies/1 returns a topic's replies oldest first" do
      topic = topic_fixture()
      first = reply_fixture(topic: topic, body: "first")
      second = reply_fixture(topic: topic, body: "second")
      _elsewhere = reply_fixture()

      assert Enum.map(Forums.list_replies(topic), & &1.id) == [first.id, second.id]
      assert Enum.all?(Forums.list_replies(topic), &Ecto.assoc_loaded?(&1.user))
    end

    test "update_reply/2 updates the reply" do
      reply = reply_fixture()

      assert {:ok, %Reply{body: "edited"}} = Forums.update_reply(reply, %{body: "edited"})
    end

    test "delete_reply/1 deletes the reply but leaves the topic alone" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)

      assert {:ok, %Reply{}} = Forums.delete_reply(reply)
      assert_raise Ecto.NoResultsError, fn -> Forums.get_reply!(reply.id) end
      assert Forums.get_topic!(topic.id)
    end

    test "reply_owner?/2 is true only for the author" do
      author = user_fixture()
      reply = reply_fixture(user: author)

      assert Forums.reply_owner?(reply, author)
      refute Forums.reply_owner?(reply, user_fixture())
      refute Forums.reply_owner?(reply, nil)
    end
  end
end
