defmodule ElxrBB.Application do
  @moduledoc """
  The board's supervision tree.

  Order matters. `PubSub` starts first because `Presence` and `Board` announce
  through it; the store starts before anything that reads from it; `Presence`
  starts last because it greets the cluster on boot and should not do so until
  the node can answer.

  Every child is `:one_for_one`. A crash in the counter flusher loses the
  current window of view counts and nothing else -- the board stays up, which
  is the whole argument for building it this way.
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ElxrBB.PubSub,
      store_child(),
      {ElxrBB.Counters, counter_opts()},
      ElxrBB.Presence
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: ElxrBB.Supervisor)
  end

  defp store_child do
    case ElxrBB.Board.Store.impl() do
      ElxrBB.Board.Store.ETS = store -> store
      other -> other
    end
  end

  defp counter_opts do
    Application.get_env(:elxrbb, ElxrBB.Counters, [])
  end
end
