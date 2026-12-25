defmodule ElxrBB.Board.Supervisor do
  @moduledoc """
  Looks after the processes that listen, watch and count.
  """

  use Supervisor

  @spec start_link(atom()) :: Supervisor.on_start()
  def start_link(board) do
    Supervisor.start_link(__MODULE__, board, name: __MODULE__)
  end

  @impl true
  def init(board) do
    views = Application.get_env(:elxrbb, ElxrBB.Board.Views, [])

    # Recent subscribes to Events, so it restarts if Events does.
    children = [
      ElxrBB.Events,
      ElxrBB.Presence,
      {ElxrBB.Board.Recent, board: board, name: ElxrBB.Board.Recent},
      {ElxrBB.Board.Views, [name: ElxrBB.Board.Views] ++ views}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end
end
