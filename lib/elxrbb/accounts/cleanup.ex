defmodule ElxrBB.Accounts.Cleanup do
  @moduledoc "Deletes links, sessions and email addresses that nobody needs any more."

  use Oban.Worker, queue: :cleanup, max_attempts: 3

  @impl Oban.Worker
  def perform(_job), do: ElxrBB.Accounts.delete_expired()
end
