defmodule ElxrBB.Board.ViewsTest do
  use ElxrBB.DataCase, async: true

  alias Ecto.Adapters.SQL.Sandbox
  alias ElxrBB.Board
  alias ElxrBB.Board.Views

  setup %{test: name} do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})

    start_views(name: name)
    %{views: name, topic: topic}
  end

  test "views at the same moment are all counted", %{views: views, topic: topic} do
    1..1_000
    |> Enum.map(fn _ -> Task.async(fn -> Views.add(views, topic.id) end) end)
    |> Task.await_many()

    assert view_count(topic) == 0
    Views.flush(views)
    assert view_count(topic) == 1_000
  end

  test "views that arrive during a save are not lost", %{views: views, topic: topic} do
    adding = Task.async(fn -> for _ <- 1..20_000, do: Views.add(views, topic.id) end)

    for _ <- 1..50, do: Views.flush(views)
    Task.await(adding)
    Views.flush(views)

    assert view_count(topic) == 20_000
  end

  test "the count is saved without being asked", %{topic: topic} do
    start_views(name: :fast_views, interval: 10)
    Views.add(:fast_views, topic.id)
    Process.sleep(200)

    assert view_count(topic) == 1
  end

  test "stopping in good order saves what was counted", %{views: views, topic: topic} do
    Views.add(views, topic.id)
    :ok = stop_supervised!(views)

    assert view_count(topic) == 1
    assert Views.add(views, topic.id) == :ok
  end

  test "a topic that does not exist is ignored", %{views: views, topic: topic} do
    Views.add(views, topic.id)
    Views.add(views, 0)
    assert Views.flush(views) == :ok
    assert view_count(topic) == 1
  end

  # The process uses the database, so it needs a share in this test's connection.
  defp start_views(opts) do
    pid = start_supervised!({Views, opts}, id: opts[:name])
    Sandbox.allow(ElxrBB.Repo, self(), pid)
  end

  defp view_count(topic) do
    {:ok, topic} = Board.fetch_topic(topic.id)
    topic.view_count
  end
end
