defmodule ElxrBB.Board.Thread do
  @moduledoc """
  Arranges a topic's posts by who answered whom.

  The posts are stored as a flat list, each with the ids of the posts above it. A thread
  is a post together with the threads that answer it.
  """

  alias ElxrBB.Board.Post

  @type t :: %{post: Post.t(), replies: [t()]}

  @doc """
  Turns a list of posts, in reading order, into threads.

  The list can be one page of a long topic. A post whose parent is on an earlier page
  starts a thread of its own.
  """
  @spec build([Post.t()]) :: [t()]
  def build(posts) do
    here = MapSet.new(posts, & &1.id)

    posts
    |> Enum.group_by(fn post ->
      parent = List.last(post.ancestors)
      if parent in here, do: parent
    end)
    |> replies_to(nil)
  end

  defp replies_to(by_parent, id) do
    for post <- Map.get(by_parent, id, []) do
      %{post: post, replies: replies_to(by_parent, post.id)}
    end
  end

  @doc "Turns threads into `{post, depth}` pairs, in the order a page shows them."
  @spec flatten([t()], non_neg_integer()) :: [{Post.t(), non_neg_integer()}]
  def flatten(threads, depth \\ 0) do
    Enum.flat_map(threads, fn thread ->
      [{thread.post, depth} | flatten(thread.replies, depth + 1)]
    end)
  end

  @doc "Counts the posts that have not been deleted."
  @spec count([t()]) :: non_neg_integer()
  def count([]), do: 0

  def count([%{post: %Post{deleted_at: nil}} = thread | rest]) do
    1 + count(thread.replies) + count(rest)
  end

  def count([thread | rest]), do: count(thread.replies) + count(rest)
end
