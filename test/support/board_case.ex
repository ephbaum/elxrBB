defmodule ElxrBB.BoardCase do
  @moduledoc """
  Test case for anything that touches the board's shared state.

  The store, the counters and the presence table are named, application-wide
  processes -- the same ones production uses -- so these tests run
  synchronously and reset between examples rather than pretending each one
  gets its own world. That costs a little wall-clock time and buys tests that
  exercise the real supervision tree.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import ElxrBB.BoardCase

      alias ElxrBB.Board
      alias ElxrBB.Board.{Forum, Post, Topic, User}
    end
  end

  setup do
    ElxrBB.Board.Store.impl().reset()
    reset_counters()
    :ok
  end

  @doc "Creates a user, raising on invalid attrs."
  def user_fixture(attrs \\ %{}) do
    {:ok, user} =
      attrs
      |> Enum.into(%{username: "user#{System.unique_integer([:positive])}"})
      |> ElxrBB.Board.create_user()

    user
  end

  @doc "Creates a forum, raising on invalid attrs."
  def forum_fixture(attrs \\ %{}) do
    {:ok, forum} =
      attrs
      |> Enum.into(%{name: "Forum #{System.unique_integer([:positive])}"})
      |> ElxrBB.Board.create_forum()

    forum
  end

  @doc "Creates a topic with its opening post, returning `{topic, post}`."
  def topic_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})
    forum = Map.get_lazy(attrs, :forum, fn -> forum_fixture() end)
    user = Map.get_lazy(attrs, :user, fn -> user_fixture() end)

    {:ok, topic, post} =
      attrs
      |> Map.drop([:forum, :user])
      |> Enum.into(%{
        forum_id: forum.id,
        user_id: user.id,
        title: "Topic #{System.unique_integer([:positive])}",
        body: "Opening post."
      })
      |> ElxrBB.Board.create_topic()

    {topic, post}
  end

  @doc "Drops every counter, including flushed bases."
  def reset_counters do
    ElxrBB.Counters.Table
    |> :ets.tab2list()
    |> Enum.each(fn {key, _base, _pending} -> ElxrBB.Counters.forget(key) end)
  end
end
