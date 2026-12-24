defmodule ElxrBB.Application do
  @moduledoc """
  Starts the processes that make up the application.
  """

  use Application

  @impl true
  def start(_type, _args) do
    # Each child needs the ones above it, and restarts if one of them does. The
    # store needs nothing, so no other crash can reach the data. Presence is above
    # the server, because open pages stay open when the server crashes.
    children = [
      {ElxrBB.Board.Store, :board},
      ElxrBB.Events,
      ElxrBB.Presence,
      {ElxrBB.Board.Server, :board},
      {ElxrBB.Board.Recent, board: :board, name: ElxrBB.Board.Recent},
      {ElxrBB.Board.Views, board: :board, name: ElxrBB.Board.Views}
    ]

    Supervisor.start_link(children, strategy: :rest_for_one, name: ElxrBB.Supervisor)
  end
end
