defmodule ElxrBB.Events do
  @moduledoc """
  Tells processes what happens on a board, on every connected node.

  A subscriber receives `{:event, event}`, where `event` is an
  `ElxrBB.Board.Event`. It can listen to a whole board (`:all`), to one forum
  (`{:forum, id}`) or to one topic (`{:topic, id}`).

  Nothing is stored. A process hears only what happens while it is subscribed, so
  subscribe first and read the board second.
  """

  alias ElxrBB.Board.Event

  @type channel :: :all | {:forum, pos_integer()} | {:topic, pos_integer()}

  @doc false
  def child_spec(_arg) do
    %{id: __MODULE__, start: {:pg, :start_link, [__MODULE__]}}
  end

  @doc "Subscribes the calling process. The subscription ends when the process does."
  @spec subscribe(atom(), channel()) :: :ok
  def subscribe(board, channel \\ :all) do
    :pg.join(__MODULE__, {board, channel}, self())
  end

  @spec unsubscribe(atom(), channel()) :: :ok
  def unsubscribe(board, channel \\ :all) do
    _ = :pg.leave(__MODULE__, {board, channel}, self())
    :ok
  end

  @doc "Sends `event` once to each process that listens to any of its channels."
  @spec publish(atom(), Event.t()) :: :ok
  def publish(board, %Event{} = event) do
    event
    |> channels()
    |> Enum.flat_map(&:pg.get_members(__MODULE__, {board, &1}))
    |> Enum.uniq()
    |> Enum.each(&send(&1, {:event, event}))
  end

  defp channels(event) do
    [:all] ++
      if(event.forum_id, do: [{:forum, event.forum_id}], else: []) ++
      if(event.topic_id, do: [{:topic, event.topic_id}], else: [])
  end
end
