defmodule ElxrBB.SearchTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.{Board, Search}

  setup do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, forum} = Board.create_forum(%{name: "Search"})

    {:ok, topic} =
      Board.create_topic(forum.id, ada.id, %{
        title: "Supervising a process",
        body: "A supervisor restarts what has crashed."
      })

    {:ok, reply} =
      Board.create_post(topic.id, ada.id, %{body: "Use links & monitors, not timers."})

    %{ada: ada, topic: topic, reply: reply}
  end

  defp found(query, opts \\ []), do: for({post, _} <- Search.posts(query, opts), do: post.id)

  test "finds other forms of a word", %{topic: topic, reply: reply} do
    assert found("restarting crashes") == [topic.last_post_id]
    assert found("LINK") == [reply.id]
    assert [%{id: id}] = Search.topics("processes")
    assert id == topic.id
  end

  test "understands quotes and a minus", %{topic: topic, reply: reply} do
    assert found(~s("supervisor restarts")) == [topic.last_post_id]
    assert found(~s("restarts supervisor")) == []
    assert found("links or crashed") == [reply.id, topic.last_post_id]
    assert found("links -timers") == []
  end

  test "marks the words, and leaves the text around them alone" do
    [{_post, excerpt}] = Search.posts("monitor")

    assert excerpt == [
             text: "Use links & ",
             match: "monitors",
             text: ", not timers."
           ]
  end

  test "does not find posts that are deleted, or words that were edited away", context do
    %{ada: ada, topic: topic, reply: reply} = context
    {:ok, _post} = Board.edit_post(reply.id, ada.id, %{body: "Use messages."})
    assert found("monitors") == []
    assert found("messages") == [reply.id]

    {:ok, _post} = Board.delete_post(topic.last_post_id, ada.id)
    assert found("supervisor") == []
  end

  test "goes on where the last page stopped", %{ada: ada, topic: topic} do
    ids =
      for n <- 1..25 do
        {:ok, post} = Board.create_post(topic.id, ada.id, %{body: "Number #{n} of many"})
        post.id
      end

    first = Search.posts("many")
    assert Search.full?(first)

    {last, _} = List.last(first)
    rest = Search.posts("many", before: last.id)
    refute Search.full?(rest)
    assert for({post, _} <- first ++ rest, do: post.id) == Enum.reverse(ids)
  end

  test "accepts anything that a visitor can type" do
    for query <- ["", "'", "\"", "a & | !", "the", "-", "\0", <<255>>, ["x"], nil] do
      assert Search.posts(query) == []
      assert Search.topics(query) == []
    end
  end
end
