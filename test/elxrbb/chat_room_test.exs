defmodule ElxrBB.ChatRoomTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.{Board, ChatRoom}

  setup do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    %{ada: ada, forum: forum}
  end

  test "a new topic is saved together with its job", %{ada: ada, forum: forum} do
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})

    assert [_only_one] = all_enqueued(worker: ChatRoom)
    assert_enqueued(worker: ChatRoom, args: %{type: "topic_started", topic_id: topic.id})
  end

  test "a topic that is not saved leaves no job", %{ada: ada, forum: forum} do
    {:error, _changeset} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: ""})
    refute_enqueued(worker: ChatRoom)
  end

  test "a reply is not news for the chat room", %{ada: ada, forum: forum} do
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
    {:ok, _post} = Board.create_post(topic.id, ada.id, %{body: "Second"})
    assert [_only_one] = all_enqueued(worker: ChatRoom)
  end

  test "the message has the author, the title and a link", context do
    test = self()

    Req.Test.stub(ChatRoom, fn conn ->
      send(test, {:message, JSON.decode!(Req.Test.raw_body(conn))["text"]})
      Req.Test.text(conn, "ok")
    end)

    topic = start_topic(context, "Tabs & <!channel>")

    assert Oban.drain_queue(queue: :chat) == %{
             success: 1,
             failure: 0,
             cancelled: 0,
             discard: 0,
             snoozed: 0
           }

    assert_received {:message, text}

    assert text ==
             "ada started “Tabs &amp; &lt;!channel&gt;”: " <>
               "http://localhost/topics/#{topic.id}-tabs-channel"
  end

  test "it tries again after a failure that may pass", context do
    start_topic(context, "Hello")

    Req.Test.stub(ChatRoom, &Req.Test.transport_error(&1, :econnrefused))
    assert %{failure: 1} = Oban.drain_queue(queue: :chat)

    Req.Test.stub(ChatRoom, &Plug.Conn.send_resp(&1, 503, "busy"))
    assert %{failure: 1} = Oban.drain_queue(queue: :chat, with_scheduled: true)

    Req.Test.stub(ChatRoom, &Req.Test.text(&1, "ok"))
    assert %{success: 1} = Oban.drain_queue(queue: :chat, with_scheduled: true)
  end

  test "it gives up when the chat room says no", context do
    start_topic(context, "Hello")

    Req.Test.stub(ChatRoom, &Plug.Conn.send_resp(&1, 404, "no such room"))
    assert %{cancelled: 1} = Oban.drain_queue(queue: :chat)
  end

  defp start_topic(%{ada: ada, forum: forum}, title) do
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: title, body: "First"})
    topic
  end
end
