defmodule ElxrBB.PubSub do
  @moduledoc """
  Cluster-wide publish/subscribe built directly on `:pg`, OTP's process groups.

  `:pg` already replicates group membership across every connected node and
  cleans up automatically when a member dies or a node disappears, so a board
  running on five machines needs no extra moving parts: a process subscribes on
  whichever node happens to be serving it, and a broadcast from any node reaches
  it.

  Topics are arbitrary terms. The board uses tuples so they stay cheap to build
  and impossible to collide:

      ElxrBB.PubSub.subscribe({:topic, topic_id})
      ElxrBB.PubSub.broadcast({:topic, topic_id}, {:post_created, post})

  Subscribers receive the message as a plain process message, so a `GenServer`
  handles it in `handle_info/2` and a LiveView in `handle_info/2` just the same.
  """

  @scope __MODULE__

  @doc false
  def child_spec(_opts) do
    %{
      id: @scope,
      start: {:pg, :start_link, [@scope]},
      type: :worker
    }
  end

  @doc """
  Subscribes the calling process to `topic`.

  Subscribing twice from the same process delivers the message twice, matching
  `:pg` semantics; call `subscribed?/1` first if you need to be idempotent.
  """
  @spec subscribe(term()) :: :ok
  def subscribe(topic), do: :pg.join(@scope, topic, self())

  @doc "Unsubscribes the calling process from `topic`."
  @spec unsubscribe(term()) :: :ok
  def unsubscribe(topic) do
    case :pg.leave(@scope, topic, self()) do
      :ok -> :ok
      :not_joined -> :ok
    end
  end

  @doc "Returns whether the calling process is subscribed to `topic`."
  @spec subscribed?(term()) :: boolean()
  def subscribed?(topic), do: self() in :pg.get_local_members(@scope, topic)

  @doc """
  Sends `message` to every subscriber of `topic` on every connected node.
  """
  @spec broadcast(term(), term()) :: :ok
  def broadcast(topic, message) do
    @scope |> :pg.get_members(topic) |> send_each(message)
  end

  @doc """
  Like `broadcast/2` but skips `pid`.

  Used when the process making a change is itself subscribed and has already
  applied the change locally.
  """
  @spec broadcast_from(pid(), term(), term()) :: :ok
  def broadcast_from(pid, topic, message) when is_pid(pid) do
    @scope |> :pg.get_members(topic) |> Enum.reject(&(&1 == pid)) |> send_each(message)
  end

  @doc """
  Sends `message` only to subscribers on the current node.

  Useful for node-local bookkeeping that would be wrong to replicate.
  """
  @spec local_broadcast(term(), term()) :: :ok
  def local_broadcast(topic, message) do
    @scope |> :pg.get_local_members(topic) |> send_each(message)
  end

  @doc "Returns every subscriber of `topic` across the cluster."
  @spec subscribers(term()) :: [pid()]
  def subscribers(topic), do: :pg.get_members(@scope, topic)

  @doc "Returns the number of subscribers of `topic` across the cluster."
  @spec subscriber_count(term()) :: non_neg_integer()
  def subscriber_count(topic), do: topic |> subscribers() |> length()

  defp send_each(pids, message) do
    Enum.each(pids, &send(&1, message))
  end
end
