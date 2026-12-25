defmodule ElxrBB.Board.ThreadTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board.{Post, Thread}

  # 1
  # ├── 2 (deleted)
  # │   └── 4
  # └── 5
  # 3
  setup do
    %{
      posts: [
        %Post{id: 1, body: "one"},
        %Post{id: 2, ancestors: [1], body: nil, deleted_at: ~U[2026-01-01 00:00:00Z]},
        %Post{id: 4, ancestors: [1, 2], body: "four"},
        %Post{id: 5, ancestors: [1], body: "five"},
        %Post{id: 3, body: "three"}
      ]
    }
  end

  test "puts each reply under the post that it answers", %{posts: posts} do
    assert [%{post: %{id: 1}, replies: [two, five]}, %{post: %{id: 3}, replies: []}] =
             Thread.build(posts)

    assert %{post: %{id: 2}, replies: [%{post: %{id: 4}}]} = two
    assert %{post: %{id: 5}, replies: []} = five
  end

  test "lists threads in reading order, with their depth", %{posts: posts} do
    order = for {post, depth} <- posts |> Thread.build() |> Thread.flatten(), do: {post.id, depth}

    assert order == [{1, 0}, {2, 1}, {4, 2}, {5, 1}, {3, 0}]
  end

  test "keeps the order when a page starts in the middle of a thread", %{posts: posts} do
    order =
      for {post, depth} <- posts |> Enum.drop(2) |> Thread.build() |> Thread.flatten(),
          do: {post.id, depth}

    assert order == [{4, 0}, {5, 0}, {3, 0}]
  end

  test "counts the posts that are not deleted", %{posts: posts} do
    assert posts |> Thread.build() |> Thread.count() == 4
    assert Thread.count([]) == 0
  end
end
