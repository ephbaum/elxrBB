defmodule ElxrBB.RateLimit do
  @moduledoc """
  Counts how often something happens, and says when it is too often.

  Time is cut into windows. Each key has one counter in an ETS table for each window.
  Every node counts for itself, and a restart forgets everything. That is good enough
  to slow someone down, which is all that this is for.
  """

  use GenServer

  @cleanup :timer.minutes(1)

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Counts one more use of `key`. At most `limit` are allowed in each window of `seconds`."
  @spec hit(term(), pos_integer(), pos_integer()) :: :ok | :error
  def hit(key, limit, seconds, now \\ System.system_time(:second)) do
    window = div(now, seconds)
    row = {key, seconds, window}
    count = :ets.update_counter(__MODULE__, row, 1, {row, 0, (window + 1) * seconds})
    if count <= limit, do: :ok, else: :error
  rescue
    # The table is missing while this process restarts. Do not lock everyone out.
    ArgumentError -> :ok
  end

  @doc "Forgets the windows that have ended."
  @spec cleanup(integer()) :: non_neg_integer()
  def cleanup(now \\ System.system_time(:second)) do
    :ets.select_delete(__MODULE__, [{{:_, :_, :"$1"}, [{:"=<", :"$1", now}], [true]}])
  end

  @impl true
  def init(nil) do
    :ets.new(__MODULE__, [:named_table, :public, write_concurrency: true])
    schedule()
    {:ok, nil}
  end

  @impl true
  def handle_info(:cleanup, state) do
    cleanup()
    schedule()
    {:noreply, state}
  end

  defp schedule, do: Process.send_after(self(), :cleanup, @cleanup)
end
