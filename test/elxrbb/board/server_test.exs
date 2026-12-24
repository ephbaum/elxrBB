defmodule ElxrBB.Board.ServerTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board.Server

  setup do
    server = start_supervised!(Server)
    {:ok, ada} = Server.create_user(server, %{username: "ada"})
    {:ok, forum} = Server.create_forum(server, %{name: "Elixir & OTP"})
    {:ok, topic} = Server.create_topic(server, forum.id, ada.id, %{title: "Hello", body: "First"})

    %{server: server, ada: ada, forum: forum, topic: topic}
  end

  test "remembers what earlier requests did", context do
    %{server: server, ada: ada, forum: forum, topic: topic} = context

    assert Server.fetch_user(server, ada.id) == {:ok, ada}
    assert Server.fetch_forum(server, forum.id) == {:ok, forum}
    assert Server.fetch_topic(server, topic.id) == {:ok, topic}
    assert Server.list_forums(server) == [forum]
    assert Server.list_topics(server, forum.id) == [topic]
    assert [%{body: "First"}] = Server.list_posts(server, topic.id)
  end

  test "a change that fails leaves the board as it was", %{server: server, forum: forum} do
    assert Server.create_forum(server, %{name: ""}) == {:error, [name: "is required"]}
    assert Server.list_forums(server) == [forum]
  end

  test "replies sent at the same moment are all kept", context do
    %{server: server, ada: ada, topic: topic} = context

    1..100
    |> Enum.map(fn n ->
      Task.async(fn -> Server.create_post(server, topic.id, ada.id, %{body: "Reply #{n}"}) end)
    end)
    |> Task.await_many()

    posts = Server.list_posts(server, topic.id)
    assert length(posts) == 101
    assert posts |> Enum.uniq_by(& &1.id) |> length() == 101
  end

  test "only one of many people can claim a username", %{server: server} do
    results =
      1..50
      |> Enum.map(fn _ ->
        Task.async(fn -> Server.create_user(server, %{username: "bob"}) end)
      end)
      |> Task.await_many()

    assert Enum.count(results, &match?({:ok, _user}, &1)) == 1
  end

  # Written out in the call, this mistake would be a compiler warning. The tag
  # hides it, so the guard has to catch it while the test runs.
  @tag attrs: [name: "A list, not a map"]
  test "a caller's mistake stops the caller, not the server", context do
    %{server: server, forum: forum, attrs: attrs} = context

    assert_raise FunctionClauseError, fn -> Server.create_forum(server, attrs) end
    assert Server.list_forums(server) == [forum]
  end
end
