defmodule ElxrBB.Notifications.EmailWorker do
  @moduledoc """
  Sends one email about all the replies that a member has not seen.

  The job waits for ten minutes. While it waits, a second job for the same person is
  not saved, so ten replies in ten minutes are one email. Someone who has read them
  by then gets no email at all.
  """

  use Oban.Worker,
    queue: :email,
    max_attempts: 10,
    unique: [period: :infinity, keys: [:user_id], states: [:scheduled, :available, :retryable]]

  use ElxrBBWeb, :verified_routes

  import Swoosh.Email

  alias ElxrBB.{Accounts, Mailer, Notifications}

  @wait_seconds 10 * 60

  @doc "The job for a user, to be done after a while."
  def later(user_id), do: new(%{user_id: user_id}, schedule_in: @wait_seconds)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    with {:ok, address} <- Accounts.reply_address(user_id),
         [_ | _] = notifications <- Notifications.list_to_email(user_id),
         {:ok, _receipt} <- notifications |> email(address) |> Mailer.deliver() do
      Notifications.mark_emailed(notifications)
    else
      {:error, reason} -> {:error, reason}
      _nothing_to_send -> :ok
    end
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(30)

  defp email(notifications, address) do
    new()
    |> to(address)
    |> from(Application.fetch_env!(:elxrbb, Mailer)[:from])
    |> subject(subject(notifications))
    |> text_body("""
    #{Enum.map_join(notifications, "\n", &line/1)}

    You can turn these emails off in your settings: #{url(~p"/settings")}
    """)
  end

  defp subject([%{post: post}]), do: "#{post.user.username} replied to you"
  defp subject(notifications), do: "#{length(notifications)} replies to you"

  defp line(%{post: post}) do
    """
    #{post.user.username} in “#{post.topic.title}”:
    #{url(~p"/topics/#{post.topic}?#{[from: post.id]}")}#post-#{post.id}
    """
  end
end
