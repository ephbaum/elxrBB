defmodule ElxrBB.Presence do
  @moduledoc """
  Who is on the board right now, tracked across the whole cluster.

  This is the "Who's Online" box every phpBB install has at the bottom of the
  index page, except it is not a table anybody writes to. Presence lives in
  memory on each node, is replicated to peers as it changes, and disappears on
  its own when a connection drops or a whole node goes away -- there is no
  session-reaping cron job because there is nothing to reap.

  ## Tracking

  A process (a LiveView, a channel, a test) tracks itself against a topic:

      {:ok, ref} = ElxrBB.Presence.track({:forum, forum_id}, user.id, %{username: user.username})

  The tracking process is monitored. When it exits -- browser closed, node
  killed, crash -- the entry is removed and a diff goes out. Tracking the same
  key twice (two browser tabs) yields two refs; the user stays online until the
  last one is gone.

  ## Reading

  `list/1` and `count/1` read from an ETS table that this server keeps warm, so
  rendering the online list on a busy index page never queues behind the
  presence server:

      ElxrBB.Presence.count({:forum, forum_id})
      #=> 42

  ## Subscribing

  Subscribe to a topic's presence feed to get diffs as they happen:

      ElxrBB.PubSub.subscribe(ElxrBB.Presence.pubsub_topic({:forum, forum_id}))
      # => {:presence_diff, {:forum, 1}, %{joins: %{7 => [%{...}]}, leaves: %{}}}

  Diffs are emitted on every node, for local and replicated changes alike.
  """

  use GenServer

  alias ElxrBB.Presence.State
  alias ElxrBB.PubSub

  @table __MODULE__.Table

  @type topic :: term()
  @type key :: term()

  # ---------------------------------------------------------------- client --

  @doc false
  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc """
  Tracks the calling process against `topic` under `key`, carrying `meta`.

  Returns a `ref` that identifies this particular presence, for `untrack/1` and
  `update/2`.
  """
  @spec track(topic(), key(), map()) :: {:ok, reference()}
  def track(topic, key, meta \\ %{}), do: track(self(), topic, key, meta)

  @doc "Tracks `pid` rather than the caller. See `track/3`."
  @spec track(pid(), topic(), key(), map()) :: {:ok, reference()}
  def track(pid, topic, key, meta) when is_pid(pid) and is_map(meta) do
    GenServer.call(__MODULE__, {:track, pid, topic, key, meta})
  end

  @doc "Removes the presence identified by `ref`."
  @spec untrack(reference()) :: :ok
  def untrack(ref) when is_reference(ref), do: GenServer.call(__MODULE__, {:untrack, ref})

  @doc """
  Replaces the meta of an existing presence, e.g. when a user starts typing.
  """
  @spec update(reference(), map() | (map() -> map())) :: :ok | {:error, :not_found}
  def update(ref, meta) when is_reference(ref),
    do: GenServer.call(__MODULE__, {:update, ref, meta})

  @doc """
  Returns everyone present on `topic` as `%{key => [meta]}`, cluster-wide.

  Served straight from ETS.
  """
  @spec list(topic()) :: %{key() => [map()]}
  def list(topic) do
    case :ets.lookup(@table, {:list, topic}) do
      [{_, presences}] -> presences
      [] -> %{}
    end
  end

  @doc "Returns how many distinct keys are present on `topic`, cluster-wide."
  @spec count(topic()) :: non_neg_integer()
  def count(topic), do: topic |> list() |> map_size()

  @doc "Returns whether `key` is present on `topic` anywhere in the cluster."
  @spec present?(topic(), key()) :: boolean()
  def present?(topic, key), do: topic |> list() |> Map.has_key?(key)

  @doc """
  The `ElxrBB.PubSub` topic carrying `{:presence_diff, topic, diff}` messages.
  """
  @spec pubsub_topic(topic()) :: {:presence, topic()}
  def pubsub_topic(topic), do: {:presence, topic}

  @doc false
  @spec fetch_state() :: State.t()
  def fetch_state, do: GenServer.call(__MODULE__, :fetch_state)

  # ---------------------------------------------------------------- server --

  @impl true
  def init(_opts) do
    :net_kernel.monitor_nodes(true)

    table = :ets.new(@table, [:named_table, :set, :protected, read_concurrency: true])

    state = %{
      presence: State.new(),
      table: table,
      # ref => {pid, topic, key}
      refs: %{},
      # pid => %{ref => true}, plus the monitor we hold on that pid
      monitors: %{}
    }

    # Nodes we are already connected to will never send us a `:nodeup`, so on
    # boot we introduce ourselves and ask for their slice in the same message.
    for node <- Node.list(), do: push_sync(node, state, :respond)

    {:ok, state}
  end

  @impl true
  def handle_call({:track, pid, topic, key, meta}, _from, state) do
    ref = make_ref()

    state =
      state
      |> monitor(pid, ref)
      |> put_ref(ref, pid, topic, key)
      |> apply_local({:put, topic, key, ref, meta})

    {:reply, {:ok, ref}, state}
  end

  def handle_call({:untrack, ref}, _from, state) do
    {:reply, :ok, forget(state, ref)}
  end

  def handle_call({:update, ref, meta}, _from, state) do
    case Map.fetch(state.refs, ref) do
      {:ok, {_pid, topic, key}} ->
        current =
          state.presence
          |> State.list(topic)
          |> Map.get(key, [])
          |> List.first()
          |> Kernel.||(%{})

        meta = if is_function(meta, 1), do: meta.(current), else: meta
        {:reply, :ok, apply_local(state, {:put, topic, key, ref, meta})}

      :error ->
        {:reply, {:error, :not_found}, state}
    end
  end

  def handle_call(:fetch_state, _from, state), do: {:reply, state.presence, state}

  @impl true
  def handle_cast({:replicate, node, op}, state) do
    {:noreply, apply_remote(state, node, op)}
  end

  def handle_cast({:sync, node, slice, respond?}, state) do
    if respond? == :respond, do: push_sync(node, state, :no_reply)

    before = state.presence
    presence = State.replace_node(before, node, slice)
    state = %{state | presence: presence}

    affected = (State.slice(before, node) |> Map.keys()) ++ Map.keys(slice)

    Enum.each(Enum.uniq(affected), &refresh_table(state, &1))
    # A sync is a bulk change; subscribers re-read rather than diffing it.
    Enum.each(Enum.uniq(affected), &broadcast_sync/1)

    {:noreply, state}
  end

  @impl true
  def handle_info({:nodeup, node}, state) do
    # Both sides see the `:nodeup`, so neither needs to ask the other to answer.
    push_sync(node, state, :no_reply)
    {:noreply, state}
  end

  def handle_info({:nodedown, node}, state) do
    topics = State.slice(state.presence, node) |> Map.keys()
    state = %{state | presence: State.drop_node(state.presence, node)}

    Enum.each(topics, fn topic ->
      refresh_table(state, topic)
      broadcast_sync(topic)
    end)

    {:noreply, state}
  end

  def handle_info({:DOWN, _monitor, :process, pid, _reason}, state) do
    refs = state.monitors |> Map.get(pid, %{}) |> Map.keys()
    state = Enum.reduce(refs, state, &forget(&2, &1))
    {:noreply, %{state | monitors: Map.delete(state.monitors, pid)}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  # ----------------------------------------------------------------- state --

  defp apply_local(state, op) do
    state = apply_op(state, node(), op, &emit_diff/2)
    for peer <- Node.list(), do: GenServer.cast({__MODULE__, peer}, {:replicate, node(), op})
    state
  end

  defp apply_remote(state, node, op), do: apply_op(state, node, op, &emit_diff/2)

  defp apply_op(state, node, op, emit) do
    presence =
      case op do
        {:put, topic, key, ref, meta} -> State.put(state.presence, node, topic, key, ref, meta)
        {:delete, topic, key, ref} -> State.delete(state.presence, node, topic, key, ref)
      end

    state = %{state | presence: presence}
    topic = elem(op, 1)
    refresh_table(state, topic)
    emit.(topic, op)
    state
  end

  defp emit_diff(topic, {:put, _topic, key, _ref, meta}) do
    broadcast_diff(topic, %{joins: %{key => [meta]}, leaves: %{}})
  end

  defp emit_diff(topic, {:delete, _topic, key, _ref}) do
    broadcast_diff(topic, %{joins: %{}, leaves: %{key => []}})
  end

  defp broadcast_diff(topic, diff) do
    PubSub.local_broadcast(pubsub_topic(topic), {:presence_diff, topic, diff})
  end

  defp broadcast_sync(topic) do
    PubSub.local_broadcast(pubsub_topic(topic), {:presence_sync, topic})
  end

  defp refresh_table(state, topic) do
    case State.list(state.presence, topic) do
      empty when map_size(empty) == 0 -> :ets.delete(state.table, {:list, topic})
      presences -> :ets.insert(state.table, {{:list, topic}, presences})
    end
  end

  defp forget(state, ref) do
    case Map.pop(state.refs, ref) do
      {nil, _refs} ->
        state

      {{pid, topic, key}, refs} ->
        state
        |> Map.put(:refs, refs)
        |> demonitor(pid, ref)
        |> apply_local({:delete, topic, key, ref})
    end
  end

  defp put_ref(state, ref, pid, topic, key) do
    %{state | refs: Map.put(state.refs, ref, {pid, topic, key})}
  end

  defp monitor(state, pid, ref) do
    case Map.fetch(state.monitors, pid) do
      {:ok, refs} ->
        %{state | monitors: Map.put(state.monitors, pid, Map.put(refs, ref, true))}

      :error ->
        Process.monitor(pid)
        %{state | monitors: Map.put(state.monitors, pid, %{ref => true})}
    end
  end

  defp demonitor(state, pid, ref) do
    case Map.fetch(state.monitors, pid) do
      {:ok, refs} ->
        case Map.delete(refs, ref) do
          empty when map_size(empty) == 0 ->
            %{state | monitors: Map.delete(state.monitors, pid)}

          remaining ->
            %{state | monitors: Map.put(state.monitors, pid, remaining)}
        end

      :error ->
        state
    end
  end

  defp push_sync(node, state, respond?) do
    GenServer.cast(
      {__MODULE__, node},
      {:sync, node(), State.slice(state.presence, node()), respond?}
    )
  end
end
