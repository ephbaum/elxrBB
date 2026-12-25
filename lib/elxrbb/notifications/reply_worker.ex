defmodule ElxrBB.Notifications.ReplyWorker do
  @moduledoc "Notifies the people whom a reply answers."

  use Oban.Worker, queue: :notifications

  alias ElxrBB.Notifications

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"type" => "reply_posted", "record_id" => post_id}}) do
    Notifications.notify(post_id)
  end
end
