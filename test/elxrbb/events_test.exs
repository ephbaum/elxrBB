defmodule ElxrBB.EventsTest do
  # Not async: some of these listen to the whole board, and would hear other tests.
  use ElxrBB.DataCase

  alias ElxrBB.Board
  alias ElxrBB.Board.{Event, Recent}
  alias ElxrBB.Events

  setup do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})

    %{ada: ada, forum: forum, topic: topic}
  end

  test "a subscriber hears what happened, and can already read it", context do
    %{ada: ada, forum: forum, topic: topic} = context
    Events.subscribe(:board, {:topic, topic.id})
    {:ok, reply} = Board.create_post(topic.id, ada.id, %{body: "Hi"})

    assert_receive {:event, %Event{type: :reply_posted, record: ^reply} = event}
    assert {event.actor_id, event.actor.username} == {ada.id, "ada"}
    assert {event.forum_id, event.topic_id} == {forum.id, topic.id}
    assert {:ok, %{body: "Hi"}} = Board.fetch_post(event.record.id)
  end

  test "each kind of change has its own event", %{ada: ada, forum: forum} do
    Events.subscribe(:board)
    {:ok, _user} = Board.create_user(%{username: "bob"})
    {:ok, _forum} = Board.create_forum(%{name: "Off topic"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Again", body: "x"})
    {:ok, post} = Board.create_post(topic.id, ada.id, %{body: "Secret"})
    {:ok, _post} = Board.edit_post(post.id, ada.id, %{body: "Still secret"})
    {:ok, _post} = Board.delete_post(post.id, ada.id)

    for type <- [:user_joined, :forum_created, :topic_started, :reply_posted, :post_edited] do
      assert_receive {:event, %Event{type: ^type}}
    end

    assert_receive {:event, %Event{type: :post_deleted, record: %{body: nil}}}
  end

  test "a subscriber hears only its own channel", %{ada: ada, forum: forum, topic: topic} do
    Events.subscribe(:board, {:topic, topic.id})
    {:ok, _topic} = Board.create_topic(forum.id, ada.id, %{title: "Other", body: "x"})
    refute_receive {:event, _event}, 50
  end

  test "an event arrives once, however many of its channels you listen to", context do
    %{ada: ada, forum: forum, topic: topic} = context
    channels = [:all, {:forum, forum.id}, {:topic, topic.id}]
    Enum.each(channels, &Events.subscribe(:board, &1))

    {:ok, _reply} = Board.create_post(topic.id, ada.id, %{body: "Hi"})
    assert_receive {:event, _event}
    refute_receive {:event, _event}, 50
  end

  test "nothing is announced when a change fails", %{ada: ada, topic: topic} do
    Events.subscribe(:board)
    {:error, _reason} = Board.create_post(topic.id, ada.id, %{body: ""})
    refute_receive {:event, _event}, 50
  end

  test "you hear nothing more after you unsubscribe" do
    Events.subscribe(:board)
    Events.unsubscribe(:board)
    {:ok, _user} = Board.create_user(%{username: "bob"})
    refute_receive {:event, _event}, 50
  end

  test "recent activity lists the newest events first, up to a limit" do
    recent = start_supervised!({Recent, board: :board})
    for n <- 1..25, do: {:ok, _user} = Board.create_user(%{username: "user#{n}"})

    names = for event <- Recent.list(recent), do: event.record.username
    assert length(names) == 20
    assert hd(names) == "user25"
  end
end
