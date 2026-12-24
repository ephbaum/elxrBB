defmodule ElxrBB.Board.ConcurrencyTest do
  use ExUnit.Case

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias ElxrBB.Board
  alias ElxrBB.Board.{Forum, Post, Topic, User}
  alias ElxrBB.Repo

  # In the sandbox a test has one connection, so its requests can never meet. These
  # tests leave the sandbox, save for real, and tidy up after themselves.
  setup do
    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Enum.each([Oban.Job, Post, Topic, Forum, User], &Repo.delete_all/1)
      end)
    end)

    Sandbox.unboxed_run(Repo, fn ->
      {:ok, ada} = Board.create_user(%{username: "ada"})
      {:ok, forum} = Board.create_forum(%{name: "Elixir"})
      {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
      %{ada: ada, topic: topic}
    end)
  end

  test "replies at the same moment are all saved and counted", %{ada: ada, topic: topic} do
    results = at_once(50, fn n -> Board.create_post(topic.id, ada.id, %{body: "Reply #{n}"}) end)
    assert Enum.all?(results, &match?({:ok, _post}, &1))

    topic = reload(topic)
    assert topic.post_count == 51
    assert topic.last_post_id == results |> Enum.map(fn {:ok, post} -> post.id end) |> Enum.max()
  end

  test "only one of many people can claim a username" do
    results = at_once(50, fn _ -> Board.create_user(%{username: "bob"}) end)
    assert Enum.count(results, &match?({:ok, _user}, &1)) == 1
  end

  test "a post that is deleted twice at once is counted once", %{ada: ada, topic: topic} do
    results = at_once(20, fn _ -> Board.delete_post(topic.last_post_id, ada.id) end)

    assert Enum.count(results, &match?({:ok, _post}, &1)) == 1
    assert reload(topic).post_count == 0
  end

  defp at_once(times, fun) do
    1..times
    |> Enum.map(fn n -> Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> fun.(n) end) end) end)
    |> Task.await_many()
  end

  defp reload(topic) do
    Sandbox.unboxed_run(Repo, fn -> Repo.one(from t in Topic, where: t.id == ^topic.id) end)
  end
end
