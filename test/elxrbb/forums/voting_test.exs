defmodule ElxrBB.Forums.VotingTest do
  use ElxrBB.DataCase, async: true

  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums

  describe "vote/3 on a topic" do
    setup do
      %{topic: topic_fixture(), user: user_fixture()}
    end

    test "an upvote scores one", %{topic: topic, user: user} do
      assert {:ok, topic} = Forums.vote(topic, user, 1)
      assert topic.score == 1
      assert topic.user_vote == 1
    end

    test "a downvote scores minus one", %{topic: topic, user: user} do
      assert {:ok, topic} = Forums.vote(topic, user, -1)
      assert topic.score == -1
      assert topic.user_vote == -1
    end

    test "voting the same way twice removes the vote", %{topic: topic, user: user} do
      {:ok, topic} = Forums.vote(topic, user, 1)
      assert {:ok, topic} = Forums.vote(topic, user, 1)

      assert topic.score == 0
      assert topic.user_vote == nil
    end

    test "changing direction moves the score by two, not one", %{topic: topic, user: user} do
      {:ok, topic} = Forums.vote(topic, user, 1)
      assert {:ok, topic} = Forums.vote(topic, user, -1)

      assert topic.score == -1
      assert topic.user_vote == -1
    end

    test "each user gets one vote", %{topic: topic, user: user} do
      other = user_fixture()

      {:ok, _} = Forums.vote(topic, user, 1)
      {:ok, _} = Forums.vote(topic, user, 1)
      {:ok, topic} = Forums.vote(topic, other, 1)

      assert topic.score == 1
    end

    test "votes from different users add up", %{topic: topic, user: user} do
      {:ok, _} = Forums.vote(topic, user, 1)
      {:ok, _} = Forums.vote(topic, user_fixture(), 1)
      {:ok, topic} = Forums.vote(topic, user_fixture(), -1)

      assert topic.score == 1
    end

    test "unvote/2 removes a vote and is safe when there is none", %{topic: topic, user: user} do
      {:ok, _} = Forums.vote(topic, user, 1)

      assert {:ok, topic} = Forums.unvote(topic, user)
      assert topic.score == 0
      assert topic.user_vote == nil

      assert {:ok, topic} = Forums.unvote(topic, user)
      assert topic.score == 0
    end
  end

  describe "vote/3 on a reply" do
    test "scores the reply and not its topic" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)
      user = user_fixture()

      assert {:ok, reply} = Forums.vote(reply, user, 1)
      assert reply.score == 1

      assert Forums.with_score(Forums.get_topic!(topic.id)).score == 0
    end

    test "nested replies score independently" do
      parent = reply_fixture()
      child = reply_fixture(parent: parent)
      user = user_fixture()

      {:ok, _} = Forums.vote(child, user, 1)

      [root] = Forums.list_reply_tree(parent.topic_id, user)

      assert root.score == 0
      assert [loaded_child] = root.children
      assert loaded_child.score == 1
      assert loaded_child.user_vote == 1
    end
  end

  describe "reading scores" do
    test "list_reply_tree/2 shows the reader their own votes only" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)
      voter = user_fixture()
      onlooker = user_fixture()

      {:ok, _} = Forums.vote(reply, voter, -1)

      assert [%{score: -1, user_vote: -1}] = Forums.list_reply_tree(topic, voter)
      assert [%{score: -1, user_vote: nil}] = Forums.list_reply_tree(topic, onlooker)
      assert [%{score: -1, user_vote: nil}] = Forums.list_reply_tree(topic)
    end

    test "list_topics/2 carries scores and can order by them" do
      forum = forum_fixture()
      popular = topic_fixture(forum: forum, title: "Popular")
      unpopular = topic_fixture(forum: forum, title: "Unpopular")

      {:ok, _} = Forums.vote(popular, user_fixture(), 1)
      {:ok, _} = Forums.vote(popular, user_fixture(), 1)
      {:ok, _} = Forums.vote(unpopular, user_fixture(), -1)

      by_score = Forums.list_topics(forum, order_by: :score)

      assert Enum.map(by_score, & &1.title) == ["Popular", "Unpopular"]
      assert Enum.map(by_score, & &1.score) == [2, -1]
    end

    test "list_topics/2 defaults to activity order" do
      forum = forum_fixture()
      old = topic_fixture(forum: forum, title: "Old")
      _new = topic_fixture(forum: forum, title: "New")

      {:ok, _} = Forums.vote(old, user_fixture(), 1)

      assert Enum.map(Forums.list_topics(forum), & &1.title) == ["New", "Old"]
    end

    test "list_topics/2 reports the reader's own vote when given one" do
      forum = forum_fixture()
      topic = topic_fixture(forum: forum)
      user = user_fixture()

      {:ok, _} = Forums.vote(topic, user, 1)

      assert [%{user_vote: 1}] = Forums.list_topics(forum, as: user)
      assert [%{user_vote: nil}] = Forums.list_topics(forum, as: user_fixture())
      assert [%{user_vote: nil}] = Forums.list_topics(forum)
    end

    test "an unvoted post scores zero rather than nil" do
      assert Forums.with_score(topic_fixture()).score == 0
      assert Forums.with_score(reply_fixture()).score == 0
    end
  end

  describe "database constraints" do
    test "the vote value is constrained at the database, not only in Elixir" do
      topic = topic_fixture()
      user = user_fixture()

      assert_raise Ecto.ConstraintError, ~r/votes_value_is_up_or_down/, fn ->
        Repo.insert!(%ElxrBB.Forums.Vote{user_id: user.id, topic_id: topic.id, value: 7})
      end
    end

    test "a vote must have exactly one target" do
      user = user_fixture()
      reply = reply_fixture()

      assert_raise Ecto.ConstraintError, ~r/votes_have_exactly_one_target/, fn ->
        Repo.insert!(%ElxrBB.Forums.Vote{user_id: user.id, value: 1})
      end

      assert_raise Ecto.ConstraintError, ~r/votes_have_exactly_one_target/, fn ->
        Repo.insert!(%ElxrBB.Forums.Vote{
          user_id: user.id,
          value: 1,
          topic_id: reply.topic_id,
          reply_id: reply.id
        })
      end
    end

    test "deleting a post deletes its votes" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)
      {:ok, _} = Forums.vote(reply, user_fixture(), 1)

      assert {:ok, _} = Forums.delete_topic(topic)
      assert Repo.aggregate(ElxrBB.Forums.Vote, :count) == 0
    end
  end
end
