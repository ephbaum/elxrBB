defmodule ElxrBB.Accounts.Cleanup do
  @moduledoc "Deletes links and sessions that are too old to use."

  use Oban.Worker, queue: :cleanup, max_attempts: 3

  @impl Oban.Worker
  def perform(_job), do: ElxrBB.Accounts.delete_expired()
end
