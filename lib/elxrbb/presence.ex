defmodule ElxrBB.Presence do
  @moduledoc """
  Knows who is on a board right now, on every connected node.

  A process enters on behalf of a user, and is taken out when it ends. Nothing has
  to tidy up. A place is the whole `:board` or one `{:topic, id}`. Visitors who are
  not signed in enter with `nil` as their user id.
  """

  @type place :: :board | {:topic, pos_integer()}
  @type user_id :: pos_integer() | nil

  @doc false
  def child_spec(_arg) do
    %{id: __MODULE__, start: {:pg, :start_link, [__MODULE__]}}
  end

  @doc "Marks the calling process as `user_id` being in `place`."
  @spec enter(atom(), user_id(), place()) :: :ok
  def enter(board, user_id, place \\ :board) do
    :pg.join(__MODULE__, {board, place, user_id}, self())
  end

  @doc "Takes the calling process out again, if it is going to live on."
  @spec leave(atom(), user_id(), place()) :: :ok
  def leave(board, user_id, place \\ :board) do
    _ = :pg.leave(__MODULE__, {board, place, user_id}, self())
    :ok
  end

  @doc "Lists the ids of the users in `place`. A user with two pages open is listed once."
  @spec users(atom(), place()) :: [pos_integer()]
  def users(board, place \\ :board) do
    ids =
      for {^board, ^place, user_id} when user_id != nil <- :pg.which_groups(__MODULE__),
          do: user_id

    Enum.sort(ids)
  end

  @doc "Counts the pages in `place` that visitors have open without signing in."
  @spec guests(atom(), place()) :: non_neg_integer()
  def guests(board, place \\ :board) do
    length(:pg.get_members(__MODULE__, {board, place, nil}))
  end

  @doc """
  Tells the calling process when anyone comes or goes, on any board.

  It receives `{ref, :join | :leave, {board, place, user_id}, pids}`, where `ref` is
  the value returned here. Take that as a sign to ask for `users/2` again.
  """
  @spec watch() :: reference()
  def watch do
    {ref, _groups} = :pg.monitor_scope(__MODULE__)
    ref
  end
end
