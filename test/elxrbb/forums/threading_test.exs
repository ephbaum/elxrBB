defmodule ElxrBB.Forums.ThreadingTest do
  use ElxrBB.DataCase, async: true

  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums
  alias ElxrBB.Forums.Reply

  describe "create_reply/4 with a parent" do
    test "nests the reply one level below its parent" do
      parent = reply_fixture()
      child = reply_fixture(parent: parent)

      assert child.parent_id == parent.id
      assert child.depth == parent.depth + 1
      assert child.topic_id == parent.topic_id
    end

    test "a top-level reply has no parent and depth zero" do
      reply = reply_fixture()

      assert reply.parent_id == nil
      assert reply.depth == 0
    end

    test "refuses to nest deeper than the maximum" do
      deepest =
        Enum.reduce(1..Reply.max_depth(), reply_fixture(), fn _, parent ->
          reply_fixture(parent: parent)
        end)

      assert deepest.depth == Reply.max_depth()

      topic = Forums.get_topic!(deepest.topic_id)

      assert {:error, changeset} =
               Forums.create_reply(topic, user_fixture(), %{body: "too deep"}, parent: deepest)

      assert "this thread cannot be nested any deeper" in errors_on(changeset).parent_id
    end

    test "refuses a parent from a different topic" do
      elsewhere = reply_fixture()
      topic = topic_fixture()

      assert {:error, changeset} =
               Forums.create_reply(topic, user_fixture(), %{body: "confused"}, parent: elsewhere)

      assert "does not belong to this topic" in errors_on(changeset).parent_id
    end

    test "refuses a parent that does not exist" do
      topic = topic_fixture()

      assert {:error, changeset} =
               Forums.create_reply(topic, user_fixture(), %{body: "orphan"}, parent: 0)

      assert "does not exist" in errors_on(changeset).parent_id
    end

    test "accepts a parent id as well as a struct" do
      parent = reply_fixture()
      topic = Forums.get_topic!(parent.topic_id)

      assert {:ok, child} =
               Forums.create_reply(topic, user_fixture(), %{body: "by id"}, parent: parent.id)

      assert child.parent_id == parent.id
    end
  end

  describe "deleting a nested reply" do
    test "takes its whole subtree with it" do
      root = reply_fixture()
      child = reply_fixture(parent: root)
      grandchild = reply_fixture(parent: child)

      assert {:ok, _} = Forums.delete_reply(child)

      assert Forums.get_reply!(root.id)
      assert_raise Ecto.NoResultsError, fn -> Forums.get_reply!(child.id) end
      assert_raise Ecto.NoResultsError, fn -> Forums.get_reply!(grandchild.id) end
    end
  end

  describe "list_reply_tree/2" do
    test "returns an empty list for a topic with no replies" do
      assert Forums.list_reply_tree(topic_fixture()) == []
    end

    test "nests children under their parents" do
      topic = topic_fixture()
      first = reply_fixture(topic: topic, body: "first")
      child = reply_fixture(parent: first, body: "child")
      grandchild = reply_fixture(parent: child, body: "grandchild")
      second = reply_fixture(topic: topic, body: "second")

      assert [root_one, root_two] = Forums.list_reply_tree(topic)

      assert root_one.id == first.id
      assert root_two.id == second.id
      assert root_two.children == []

      assert [loaded_child] = root_one.children
      assert loaded_child.id == child.id

      assert [loaded_grandchild] = loaded_child.children
      assert loaded_grandchild.id == grandchild.id
      assert loaded_grandchild.children == []
    end

    test "counts descendants at every level" do
      topic = topic_fixture()
      root = reply_fixture(topic: topic)
      child = reply_fixture(parent: root)
      reply_fixture(parent: child)
      reply_fixture(parent: root)

      assert [loaded_root] = Forums.list_reply_tree(topic)
      assert loaded_root.descendants_count == 3

      [loaded_child, loaded_sibling] = Enum.sort_by(loaded_root.children, & &1.id)
      assert loaded_child.descendants_count == 1
      assert loaded_sibling.descendants_count == 0
    end

    test "keeps replies from other topics out" do
      topic = topic_fixture()
      mine = reply_fixture(topic: topic)
      _theirs = reply_fixture()

      assert [only] = Forums.list_reply_tree(topic)
      assert only.id == mine.id
    end

    test "preloads authors" do
      topic = topic_fixture()
      reply = reply_fixture(topic: topic)
      reply_fixture(parent: reply)

      assert [root] = Forums.list_reply_tree(topic)
      assert root.user.username
      assert [child] = root.children
      assert child.user.username
    end
  end
end
