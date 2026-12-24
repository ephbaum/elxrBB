defmodule ElxrBB.Board.Views do
  @moduledoc """
  Counts how often topics are viewed, without a write to the board for each view.

  Views are added up in an ETS table. Every few seconds the totals go to the board as
  one change. A crash loses the views since the last time, and nothing else.
  """

  use GenServer

  alias ElxrBB.Board.Server

  @interval 10_000

  @doc """
  Starts counting for the board named by `:board`.

  `:name` names both the process and its table. `:interval` is the time between
  saves, in milliseconds.
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.fetch!(opts, :name))
  end

  @doc """
  Counts one view of a topic. Runs in the process that calls it, and always returns
  `:ok`: a page must not fail because its view could not be counted.
  """
  @spec add(atom(), pos_integer()) :: :ok
  def add(name \\ __MODULE__, topic_id) when is_integer(topic_id) do
    :ets.update_counter(name, topic_id, 1, {topic_id, 0})
    :ok
  rescue
    # The table is missing while this process restarts.
    ArgumentError -> :ok
  end

  @doc "Saves the views counted so far, without waiting for the next time."
  @spec flush(atom()) :: :ok
  def flush(name \\ __MODULE__), do: GenServer.call(name, :flush)

  @impl true
  def init(opts) do
    # Without this, a supervisor's request to stop would end the process at once,
    # and terminate/2 would not run.
    Process.flag(:trap_exit, true)

    name = Keyword.fetch!(opts, :name)
    :ets.new(name, [:named_table, :public, write_concurrency: true])

    state = %{
      table: name,
      board: Keyword.fetch!(opts, :board),
      interval: Keyword.get(opts, :interval, @interval)
    }

    schedule(state)
    {:ok, state}
  end

  @impl true
  def handle_call(:flush, _from, state) do
    save(state)
    {:reply, :ok, state}
  end

  @impl true
  def handle_info(:flush, state) do
    save(state)
    schedule(state)
    {:noreply, state}
  end

  @impl true
  def terminate(_reason, state), do: save(state)

  defp schedule(state), do: Process.send_after(self(), :flush, state.interval)

  # take/2 reads a row and removes it in one step. A view that arrives after that
  # starts a new row, so none is lost in between.
  defp save(state) do
    counts =
      for {topic_id, _} <- :ets.tab2list(state.table),
          {^topic_id, count} <- :ets.take(state.table, topic_id),
          into: %{},
          do: {topic_id, count}

    if counts != %{}, do: Server.add_views(state.board, counts), else: :ok
  end
end
