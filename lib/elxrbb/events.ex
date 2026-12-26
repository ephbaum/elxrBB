defmodule ElxrBB.Events do
  @moduledoc """
  Tells processes what happens on a board, on every connected node.

  A subscriber receives `{:event, event}`, where `event` is an
  `ElxrBB.Board.Event`. It can listen to a whole board (`:all`), to one forum
  (`{:forum, id}`), to one topic (`{:topic, id}`) or to one user (`{:user, id}`).

  A process hears only what happens while it is subscribed, so subscribe first and
  read the board second.

  Work that must not be lost is a job instead. `enqueue/1` saves one for each worker
  in `@workers` that wants the event, in the same transaction as the change.
  """

  alias ElxrBB.Board.Event

  # Each worker, and the types of event that it wants.
  @workers [
    {ElxrBB.ChatRoom, [:topic_started]},
    {ElxrBB.Notifications.ReplyWorker, [:reply_posted]}
  ]

  @type channel :: :all | {:forum | :topic | :user, pos_integer()}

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

  @doc """
  Saves the jobs that `event` leads to. Call this inside the transaction that makes
  the change, so that both are saved or neither is.
  """
  @spec enqueue(Event.t()) :: :ok
  def enqueue(%Event{} = event) do
    jobs = for {worker, types} <- @workers, event.type in types, do: worker.new(args(event))
    Oban.insert_all(jobs)
    :ok
  end

  # A job is stored as JSON and may run much later. It gets ids, and looks up the
  # records when it runs.
  defp args(event) do
    %{
      type: event.type,
      at: event.at,
      record_id: event.record.id,
      actor_id: event.actor_id,
      forum_id: event.forum_id,
      topic_id: event.topic_id
    }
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

  # What happens to a member is not news for the whole board.
  defp channels(%Event{type: type, record: user})
       when type in [:user_suspended, :user_restored, :role_changed],
       do: [{:user, user.id}]

  defp channels(%Event{type: :user_left, record: user}), do: [:all, {:user, user.id}]

  defp channels(event) do
    [:all] ++
      if(event.forum_id, do: [{:forum, event.forum_id}], else: []) ++
      if(event.topic_id, do: [{:topic, event.topic_id}], else: [])
  end
end
