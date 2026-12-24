defmodule ElxrBB.Application do
  @moduledoc """
  Starts the processes that make up the application.
  """

  use Application

  @impl true
  def start(_type, _args) do
    # The server fills its board from the store, so it starts second. It also
    # restarts if the store does.
    children = [
      {ElxrBB.Board.Store, :board},
      {ElxrBB.Board.Server, :board}
    ]

    Supervisor.start_link(children, strategy: :rest_for_one, name: ElxrBB.Supervisor)
  end
end
