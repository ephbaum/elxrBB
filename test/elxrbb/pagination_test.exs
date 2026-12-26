defmodule ElxrBB.PaginationTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.Board

  setup do
    {:ok, ada} = Board.create_user(%{username: "ada"})
    {:ok, forum} = Board.create_forum(%{name: "Pages"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Long", body: "0"})
    %{ada: ada, forum: forum, topic: topic}
  end

  defp reply(topic, user, parent_id \\ nil) do
    {:ok, post} = Board.create_post(topic.id, user.id, %{body: "Text", parent_id: parent_id})
    post
  end

  defp ids(records), do: Enum.map(records, & &1.id)

  # Follows the links from the first page to the last.
  defp pages(topic, from \\ nil) do
    posts = Board.list_posts(topic.id, from: from)

    case Board.neighbours(topic.id, posts) do
      {_previous, nil} -> [posts]
      {_previous, next} -> [posts | pages(topic, next)]
    end
  end

  test "every post is on one page, below the post that it answers", context do
    %{ada: ada, topic: topic} = context
    tops = for _ <- 1..60, do: reply(topic, ada).id
    # The newest posts answer the oldest one, so they belong on the first page.
    answers = for _ <- 1..60, do: reply(topic, ada, hd(tops)).id

    pages = pages(topic)
    expected = [topic.last_post_id, hd(tops)] ++ answers ++ tl(tops)
    assert Enum.flat_map(pages, &ids/1) == expected
    assert Enum.map(pages, &length/1) == [50, 50, 21]

    # The way back leads through the same pages.
    [first, second, third] = Enum.map(pages, &hd(&1).id)
    assert {^second, nil} = Board.neighbours(topic.id, List.last(pages))
    assert {^first, ^third} = Board.neighbours(topic.id, Enum.at(pages, 1))
    assert {nil, ^second} = Board.neighbours(topic.id, hd(pages))
  end

  test "a page can start at any post, but not at one from another topic", context do
    %{ada: ada, forum: forum, topic: topic} = context
    [_, two] = for _ <- 1..2, do: reply(topic, ada).id
    {:ok, other} = Board.create_topic(forum.id, ada.id, %{title: "Other", body: "Text"})

    assert ids(Board.list_posts(topic.id, from: two)) == [two]
    assert ids(Board.list_posts(other.id, from: two)) == [other.last_post_id]
  end

  test "replies stop moving to the right after 8 levels", %{ada: ada, topic: topic} do
    posts = Enum.scan(1..12, reply(topic, ada), fn _, parent -> reply(topic, ada, parent.id) end)

    assert Enum.map(posts, &length(&1.ancestors)) == [1, 2, 3, 4, 5, 6, 7, 8, 8, 8, 8, 8]
    assert topic.id |> Board.list_posts() |> Enum.take(-12) |> ids() == ids(posts)
  end

  test "topics that move up do not hide others from the next page", context do
    %{ada: ada, forum: forum, topic: oldest} = context

    topics =
      for n <- 1..34 do
        {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Topic #{n}", body: "Text"})
        topic
      end

    first = Board.list_topics(forum.id)
    assert ids(first) == topics |> Enum.reverse() |> Enum.take(30) |> ids()
    next = Board.next_topics(forum.id, first)

    # While someone reads the first page, somebody answers in the oldest topic.
    reply(oldest, ada)

    second = Board.list_topics(forum.id, before: next)
    assert ids(second) == topics |> Enum.take(4) |> Enum.reverse() |> ids()
    assert Board.next_topics(forum.id, second) == nil
    assert hd(Board.list_topics(forum.id)).id == oldest.id
  end
end
