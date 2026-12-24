defmodule ElxrBB.EventsTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board.{Event, Recent, Server, Store}
  alias ElxrBB.Events

  setup %{test: board} do
    start_supervised!({Store, board})
    start_supervised!({Server, board})
    {:ok, ada} = Server.create_user(board, %{username: "ada"})
    {:ok, forum} = Server.create_forum(board, %{name: "Elixir"})
    {:ok, topic} = Server.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "First"})

    %{board: board, ada: ada, forum: forum, topic: topic}
  end

  test "a subscriber hears what happened, and can already read it", context do
    %{board: board, ada: ada, topic: topic} = context
    Events.subscribe(board, {:topic, topic.id})
    {:ok, reply} = Server.create_post(board, topic.id, ada.id, %{body: "Hi"})

    assert_receive {:event, %Event{type: :reply_posted, record: ^reply} = event}
    assert event.actor_id == ada.id
    assert Server.fetch_post(board, event.record.id) == {:ok, reply}
  end

  test "a subscriber hears only its own channel", context do
    %{board: board, ada: ada, forum: forum, topic: topic} = context
    Events.subscribe(board, {:topic, topic.id})

    {:ok, _topic} = Server.create_topic(board, forum.id, ada.id, %{title: "Other", body: "x"})
    refute_receive {:event, _event}, 50
  end

  test "an event arrives once, however many of its channels you listen to", context do
    %{board: board, ada: ada, forum: forum, topic: topic} = context

    for channel <- [:all, {:forum, forum.id}, {:topic, topic.id}],
        do: Events.subscribe(board, channel)

    {:ok, _reply} = Server.create_post(board, topic.id, ada.id, %{body: "Hi"})
    assert_receive {:event, _event}
    refute_receive {:event, _event}, 50
  end

  test "nothing is announced when a change fails", %{board: board, ada: ada, topic: topic} do
    Events.subscribe(board)
    {:error, _reason} = Server.create_post(board, topic.id, ada.id, %{body: ""})
    refute_receive {:event, _event}, 50
  end

  test "you hear nothing more after you unsubscribe", %{board: board} do
    Events.subscribe(board)
    Events.unsubscribe(board)
    {:ok, _user} = Server.create_user(board, %{username: "bob"})
    refute_receive {:event, _event}, 50
  end

  test "recent activity lists the newest events first, up to a limit", %{board: board} do
    recent = start_supervised!({Recent, board: board})
    for n <- 1..25, do: {:ok, _user} = Server.create_user(board, %{username: "user#{n}"})

    names = for event <- Recent.list(recent), do: event.record.username
    assert length(names) == 20
    assert hd(names) == "user25"
  end
end
