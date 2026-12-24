defmodule ElxrBB.Board.ViewsTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board.{Server, Store, Views}
  alias ElxrBB.Events

  setup %{test: board} do
    views = :"#{board} views"
    start_supervised!({Store, board})
    start_supervised!({Server, board})
    start_supervised!({Views, board: board, name: views})

    {:ok, ada} = Server.create_user(board, %{username: "ada"})
    {:ok, forum} = Server.create_forum(board, %{name: "Elixir"})
    {:ok, topic} = Server.create_topic(board, forum.id, ada.id, %{title: "Hello", body: "First"})

    %{board: board, views: views, topic: topic}
  end

  test "views at the same moment are all counted", context do
    %{board: board, views: views, topic: topic} = context

    1..1_000
    |> Enum.map(fn _ -> Task.async(fn -> Views.add(views, topic.id) end) end)
    |> Task.await_many()

    assert view_count(board, topic) == 0
    Views.flush(views)
    assert view_count(board, topic) == 1_000
  end

  test "views that arrive during a save are not lost", context do
    %{board: board, views: views, topic: topic} = context
    adding = Task.async(fn -> for _ <- 1..20_000, do: Views.add(views, topic.id) end)

    for _ <- 1..50, do: Views.flush(views)
    Task.await(adding)
    Views.flush(views)

    assert view_count(board, topic) == 20_000
  end

  test "the count is saved without being asked", %{board: board, topic: topic} do
    start_supervised!({Views, board: board, name: :"#{board} fast", interval: 10}, id: :fast)
    Views.add(:"#{board} fast", topic.id)
    Process.sleep(200)

    assert view_count(board, topic) == 1
  end

  test "stopping in good order saves what was counted", context do
    %{board: board, views: views, topic: topic} = context
    Views.add(views, topic.id)
    :ok = stop_supervised!(Views)

    assert view_count(board, topic) == 1
    assert Views.add(views, topic.id) == :ok
  end

  test "a topic that does not exist is ignored, and nothing is announced", context do
    %{board: board, views: views, topic: topic} = context
    Events.subscribe(board)
    Views.add(views, topic.id)
    Views.add(views, 999)
    assert Views.flush(views) == :ok

    assert view_count(board, topic) == 1
    refute_receive {:event, _event}, 50
  end

  defp view_count(board, topic) do
    {:ok, topic} = Server.fetch_topic(board, topic.id)
    topic.view_count
  end
end
