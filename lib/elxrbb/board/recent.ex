defmodule ElxrBB.Board.Recent do
  @moduledoc """
  Remembers the latest events on a board, for a "recent activity" list.

  It learns everything from `ElxrBB.Events`. Nothing else knows that it exists.
  """

  use GenServer

  alias ElxrBB.Board.Event
  alias ElxrBB.Events

  @limit 20

  @doc "Starts a list for the board named by `:board`. Pass `:name` to register it."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    {board, opts} = Keyword.pop!(opts, :board)
    GenServer.start_link(__MODULE__, board, opts)
  end

  @doc "Lists up to #{@limit} events, newest first."
  @spec list(GenServer.server()) :: [Event.t()]
  def list(recent \\ __MODULE__), do: GenServer.call(recent, :list)

  @impl true
  def init(board) do
    :ok = Events.subscribe(board)
    {:ok, []}
  end

  @impl true
  def handle_call(:list, _from, events), do: {:reply, events, events}

  @impl true
  def handle_info({:event, event}, events) do
    {:noreply, Enum.take([event | events], @limit)}
  end
end
