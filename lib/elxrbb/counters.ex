defmodule ElxrBB.Counters do
  @moduledoc """
  Write-heavy counters (topic views, post counts, forum totals) kept in ETS and
  flushed to durable storage in batches.

  Every phpBB install eventually discovers that `UPDATE topics SET views =
  views + 1` on every page load is the single hottest write in the database,
  and that it is contending on exactly the rows people are looking at. The
  count is also the least important number on the page -- nobody minds if it is
  a few seconds stale.

  So counters here are incremented with `:ets.update_counter/3`, which is an
  atomic operation performed by the calling process against a table opened with
  `write_concurrency`. Ten thousand concurrent readers of a hot topic do not
  queue behind a `GenServer` and do not touch the database at all. A flusher
  process periodically drains the accumulated deltas and hands them to a sink
  in one batch.

  ## Accuracy

  `get/1` returns `base + pending`: whatever was last read back from storage
  plus everything accumulated since. Reads are always current even though
  writes are deferred.

  Draining is lossless under concurrency. The flusher reads a pending value and
  then subtracts *exactly that value*, so increments landing during the flush
  survive into the next batch rather than being clobbered.

  What is deliberately not guaranteed: durability of the last window. If a node
  dies between flushes, the deltas it held are gone. For view counts that is
  the correct trade; anything that must not be lost (a moderation log, a post)
  is written through the store, not counted here.

  ## Sinks

  The flusher calls a sink function with `%{key => delta}`. The default sink
  discards, which is what tests and a dev box want; production passes a
  function that writes through to Postgres.
  """

  use GenServer

  @table __MODULE__.Table
  @default_interval :timer.seconds(10)

  @type key :: term()
  @type sink :: (%{key() => integer()} -> any())

  # Record layout: {key, base, pending}
  @base_pos 2
  @pending_pos 3

  # ---------------------------------------------------------------- client --

  @doc """
  Starts the flusher.

  ## Options

    * `:interval` - milliseconds between flushes (default #{@default_interval});
      `:infinity` disables periodic flushing, for tests that call `flush/0`.
    * `:sink` - a 1-arity function receiving `%{key => delta}`.
  """
  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc """
  Adds `delta` to `key` and returns the new total. Atomic and lock-free.
  """
  @spec bump(key(), integer()) :: integer()
  def bump(key, delta \\ 1) when is_integer(delta) do
    ensure_row(key)
    [base, pending] = :ets.update_counter(@table, key, [{@base_pos, 0}, {@pending_pos, delta}])
    base + pending
  end

  @doc "Returns the current value of `key`, including unflushed deltas."
  @spec get(key()) :: integer()
  def get(key) do
    case :ets.lookup(@table, key) do
      [{^key, base, pending}] -> base + pending
      [] -> 0
    end
  end

  @doc "Returns `%{key => value}` for `keys`, in one pass."
  @spec get_many([key()]) :: %{key() => integer()}
  def get_many(keys), do: Map.new(keys, &{&1, get(&1)})

  @doc """
  Seeds `key` with a value read back from durable storage.

  Called on cache miss to make `get/1` accurate without waiting for a flush.
  """
  @spec put_base(key(), integer()) :: :ok
  def put_base(key, value) when is_integer(value) do
    ensure_row(key)
    :ets.update_element(@table, key, {@base_pos, value})
    :ok
  end

  @doc "Drops `key` entirely, discarding any unflushed delta."
  @spec forget(key()) :: :ok
  def forget(key) do
    :ets.delete(@table, key)
    :ok
  end

  @doc """
  Drains pending deltas to the sink now and returns what was drained.

  Blocks until the sink has run, so a test can assert on the effect.
  """
  @spec flush() :: %{key() => integer()}
  def flush, do: GenServer.call(__MODULE__, :flush)

  @doc """
  Changes the sink or the flush interval on the running server.

  The production sink needs a database connection, which starts after this
  server does; rather than order the supervision tree around that, the
  persistence layer installs its sink once it is ready.

  ## Options

    * `:sink` - a 1-arity function receiving `%{key => delta}`
    * `:interval` - milliseconds between flushes, or `:infinity`
  """
  @spec configure(keyword()) :: :ok
  def configure(opts), do: GenServer.call(__MODULE__, {:configure, opts})

  @doc "Returns the deltas waiting to be flushed, without draining them."
  @spec pending() :: %{key() => integer()}
  def pending do
    @table
    |> :ets.tab2list()
    |> Enum.reject(fn {_key, _base, pending} -> pending == 0 end)
    |> Map.new(fn {key, _base, pending} -> {key, pending} end)
  end

  # ---------------------------------------------------------------- server --

  @impl true
  def init(opts) do
    :ets.new(@table, [
      :named_table,
      :set,
      :public,
      write_concurrency: true,
      read_concurrency: true
    ])

    state = %{
      interval: Keyword.get(opts, :interval, @default_interval),
      sink: Keyword.get(opts, :sink, &discard/1)
    }

    {:ok, schedule(state)}
  end

  @impl true
  def handle_call(:flush, _from, state), do: {:reply, drain(state), state}

  def handle_call({:configure, opts}, _from, state) do
    stopped? = state.interval == :infinity

    state = %{
      state
      | sink: Keyword.get(opts, :sink, state.sink),
        interval: Keyword.get(opts, :interval, state.interval)
    }

    # Arm the timer only when turning a stopped flusher back on. A timer that
    # is already running picks the new interval up on its next tick, rather
    # than having a second one stacked on top of it here.
    state = if stopped? and state.interval != :infinity, do: schedule(state), else: state

    {:reply, :ok, state}
  end

  @impl true
  def handle_info(:flush, state) do
    drain(state)
    {:noreply, schedule(state)}
  end

  def handle_info(_message, state), do: {:noreply, state}

  # Draining subtracts exactly the delta we observed, so increments that land
  # between the read and the subtraction are carried into the next window
  # instead of being lost.
  defp drain(state) do
    drained =
      @table
      |> :ets.tab2list()
      |> Enum.reduce(%{}, fn
        {_key, _base, 0}, acc ->
          acc

        {key, _base, delta}, acc ->
          :ets.update_counter(@table, key, [{@base_pos, delta}, {@pending_pos, -delta}])
          Map.put(acc, key, delta)
      end)

    if drained != %{}, do: state.sink.(drained)
    drained
  end

  defp schedule(%{interval: :infinity} = state), do: state

  defp schedule(state) do
    Process.send_after(self(), :flush, state.interval)
    state
  end

  defp ensure_row(key) do
    :ets.insert_new(@table, {key, 0, 0})
  end

  defp discard(_deltas), do: :ok
end
