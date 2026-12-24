defmodule ElxrBB.Board.Store do
  @moduledoc """
  An ETS table with every record on a board.

  The process here owns the table and does nothing else, so it has no reason to
  crash. The other functions run in the process that calls them. Any process may
  read. Only `ElxrBB.Board.Server` should write, because it checks the rules.
  """

  use GenServer

  @doc "Creates the table and keeps it alive. `table` is its name."
  @spec start_link(atom()) :: GenServer.on_start()
  def start_link(table) when is_atom(table), do: GenServer.start_link(__MODULE__, table)

  @doc "Saves the records together. A reader sees all of them or none."
  @spec put(atom(), [struct()]) :: :ok
  def put(table, records) do
    :ets.insert(table, for(record <- records, do: {{record.__struct__, record.id}, record}))
    :ok
  end

  @doc "Finds the record of type `module` with this `id`."
  @spec fetch(atom(), module(), pos_integer()) :: {:ok, struct()} | :error
  def fetch(table, module, id) do
    case :ets.lookup(table, {module, id}) do
      [{_key, record}] -> {:ok, record}
      [] -> :error
    end
  end

  @doc "Lists the records of type `module` whose fields equal `fields`, in no order."
  @spec list(atom(), module(), map()) :: [struct()]
  def list(table, module, fields \\ %{}) do
    for {_key, record} <- :ets.match_object(table, {{module, :_}, fields}), do: record
  end

  @doc "Lists every record, in no order."
  @spec all(atom()) :: [struct()]
  def all(table) do
    for {_key, record} <- :ets.tab2list(table), do: record
  end

  @impl true
  def init(table) do
    :ets.new(table, [:named_table, :public, read_concurrency: true])
    {:ok, table}
  end
end
