defmodule ElxrBB.ModerationTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.{Audit, Board, Events, Repo}
  alias ElxrBB.Audit.Entry

  setup do
    [ada, mod, admin] =
      for name <- ~w(ada mod admin) do
        {:ok, user} = Board.create_user(%{username: name})
        user
      end

    {:ok, mod} = Board.set_role(:system, mod.id, :moderator)
    {:ok, admin} = Board.set_role(:system, admin.id, :admin)
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
    [post] = Board.list_posts(topic.id)

    %{ada: ada, mod: mod, admin: admin, forum: forum, topic: topic, post: post}
  end

  describe "removing posts" do
    test "a moderator can remove any post, with a reason", context do
      %{ada: ada, mod: mod, topic: topic, post: post} = context
      assert {:ok, %{body: nil}} = Board.delete_post(post.id, mod.id, " Spam ")

      assert [%{deleted_by_id: by}] = Board.list_posts(topic.id)
      assert by == mod.id
      assert [entry | _] = Audit.list()
      assert {entry.type, entry.reason} == {:post_deleted, "Spam"}
      assert {entry.actor.username, entry.user.username} == {"mod", ada.username}
      assert {entry.post_id, entry.topic.title} == {post.id, "Hello"}
    end

    test "without a reason nothing happens at all", %{mod: mod, topic: topic, post: post} do
      before = Audit.list()

      for reason <- [nil, "", "  "] do
        assert errors_on(Board.delete_post(post.id, mod.id, reason)) ==
                 %{reason: ["can't be blank"]}
      end

      assert {:ok, %{body: "First", deleted_at: nil}} = Board.fetch_post(post.id)
      assert {:ok, %{post_count: 1}} = Board.fetch_topic(topic.id)
      assert Audit.list() == before
    end

    test "authors who delete their own posts are not in the log", %{ada: ada, post: post} do
      before = Audit.list()
      assert {:ok, _post} = Board.delete_post(post.id, ada.id)
      assert Audit.list() == before
    end
  end

  test "only moderators can write in a locked topic, until it is unlocked", context do
    %{ada: ada, mod: mod, topic: topic} = context
    assert Board.lock_topic(topic.id, ada.id) == {:error, :not_allowed}
    assert {:ok, _topic} = Board.lock_topic(topic.id, mod.id)

    assert Board.create_post(topic.id, ada.id, %{body: "But"}) == {:error, :not_allowed}
    assert {:ok, _post} = Board.create_post(topic.id, mod.id, %{body: "Enough."})

    assert {:ok, _topic} = Board.unlock_topic(topic.id, mod.id)
    assert {:ok, _post} = Board.create_post(topic.id, ada.id, %{body: "Thanks"})
  end

  test "a suspended member cannot write, until they are restored", context do
    %{ada: ada, mod: mod, forum: forum, topic: topic, post: post} = context
    assert %{reason: [_]} = errors_on(Board.suspend_user(mod.id, ada.id, ""))
    assert {:ok, _user} = Board.suspend_user(mod.id, ada.id, "Spam")

    attrs = %{title: "More", body: "Spam"}
    assert Board.create_topic(forum.id, ada.id, attrs) == {:error, :not_allowed}
    assert Board.create_post(topic.id, ada.id, attrs) == {:error, :not_allowed}
    assert Board.edit_post(post.id, ada.id, attrs) == {:error, :not_allowed}

    assert {:ok, _user} = Board.restore_user(mod.id, ada.id)
    assert {:ok, _post} = Board.create_post(topic.id, ada.id, attrs)
  end

  test "someone who loses their role loses its power at once", context do
    %{mod: mod, admin: admin, topic: topic} = context
    assert {:ok, _user} = Board.set_role(admin.id, mod.id, "member")
    # `mod` is an old copy that still says :moderator, but only its id counts.
    assert Board.lock_topic(topic.id, mod.id) == {:error, :not_allowed}
  end

  test "roles are given by admins, and only real ones", %{ada: ada, mod: mod, admin: admin} do
    assert Board.set_role(mod.id, ada.id, :admin) == {:error, :not_allowed}
    assert Board.set_role(admin.id, admin.id, :member) == {:error, :not_allowed}
    assert %{role: ["is invalid"]} = errors_on(Board.set_role(admin.id, ada.id, "emperor"))
    assert {:ok, %{role: :moderator}} = Board.set_role(admin.id, ada.id, "moderator")
    assert [%{type: :role_changed, role: :moderator} | _] = Audit.list()
  end

  test "only an admin can open a forum", %{mod: mod, admin: admin} do
    assert Board.open_forum(mod.id, %{name: "Mine"}) == {:error, :not_allowed}
    assert {:ok, _forum} = Board.open_forum(admin.id, %{name: "News"})
    assert [%{type: :forum_created, forum: %{name: "News"}} | _] = Audit.list()
  end

  test "what happens to a member is announced only to those who watch them", context do
    %{ada: ada, mod: mod} = context
    me = self()

    all =
      spawn_link(fn ->
        Events.subscribe(:board)
        send(me, :ready)
        receive do: ({:event, %{record: %{id: id}}} when id == ada.id -> send(me, :leaked))
      end)

    assert_receive :ready
    Events.subscribe(:board, {:user, ada.id})
    {:ok, _user} = Board.suspend_user(mod.id, ada.id, "Spam")

    assert_receive {:event, %{type: :user_suspended}}
    refute_receive :leaked, 50
    assert Process.alive?(all)
  end

  test "an entry cannot be changed or removed" do
    for change <- [&Repo.delete_all/1, &Repo.update_all(&1, set: [reason: "Nothing"])] do
      assert_raise Postgrex.Error, ~r/the audit log cannot be changed/, fn ->
        # A savepoint keeps the test's own transaction usable after the error.
        Repo.transaction(fn -> change.(Entry) end, mode: :savepoint)
      end
    end
  end
end
