defmodule ElxrBB.Board.Supervisor do
  @moduledoc """
  Looks after the processes that make up one board.
  """

  use Supervisor

  @spec start_link(atom()) :: Supervisor.on_start()
  def start_link(board) do
    Supervisor.start_link(__MODULE__, board, name: __MODULE__)
  end

  @impl true
  def init(board) do
    # Each child needs the ones above it, and restarts if one of them does. The
    # store needs nothing, so no other crash can reach the data. Presence is above
    # the server, because open pages stay open when the server crashes.
    children = [
      {ElxrBB.Board.Store, board},
      ElxrBB.Events,
      ElxrBB.Presence,
      {ElxrBB.Board.Server, board},
      {ElxrBB.Board.Recent, board: board, name: ElxrBB.Board.Recent},
      {ElxrBB.Board.Views, board: board, name: ElxrBB.Board.Views}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end
end
