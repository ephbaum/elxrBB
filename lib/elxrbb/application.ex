defmodule ElxrBB.Application do
  @moduledoc """
  Starts the processes that make up the application.
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ElxrBB.Repo,
      {ElxrBB.Board.Supervisor, :board},
      {Oban, Application.fetch_env!(:elxrbb, Oban)},
      {Phoenix.PubSub, name: ElxrBB.PubSub},
      {DNSCluster, query: Application.get_env(:elxrbb, :cluster) || :ignore},
      ElxrBB.RateLimit,
      ElxrBBWeb.Endpoint
    ]

    # Each part restarts separately. A crash in one of them must not close the pages
    # that people have open.
    Supervisor.start_link(children, strategy: :one_for_one, name: ElxrBB.Supervisor)
  end
end
