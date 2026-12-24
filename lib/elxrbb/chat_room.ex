defmodule ElxrBB.ChatRoom do
  @moduledoc """
  Tells a chat room, such as a Slack channel, about each new topic.

  It posts to the address in `CHAT_URL`. Without one it does nothing.

  A message can arrive twice. If the answer to a request gets lost, nobody can know
  whether the message was posted, and the job tries again.
  """

  # With 15 attempts, each after a longer wait, a job keeps trying for nine hours.
  use Oban.Worker, queue: :chat, max_attempts: 15
  use ElxrBBWeb, :verified_routes

  alias ElxrBB.Board

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"type" => "topic_started"} = args}) do
    case config()[:url] do
      nil -> :ok
      url -> tell(url, args)
    end
  end

  # A job that hangs would block the queue.
  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(30)

  defp tell(url, args) do
    with {:ok, topic} <- Board.fetch_topic(args["topic_id"]),
         {:ok, user} <- Board.fetch_user(args["actor_id"]) do
      text = "#{user.username} started “#{escape(topic.title)}”: #{url(~p"/topics/#{topic}")}"
      post(url, text)
    else
      {:error, reason} -> {:cancel, reason}
    end
  end

  # Oban does the retrying, so Req must not. A redirect could lead anywhere.
  defp post(url, text) do
    [url: url, json: %{text: text}, retry: false, redirect: false, receive_timeout: 10_000]
    |> Keyword.merge(Keyword.take(config(), [:plug]))
    |> Req.post()
    |> case do
      {:ok, %{status: status}} when status in 200..299 -> :ok
      {:ok, %{status: status}} when status in [408, 429] or status >= 500 -> {:error, status}
      {:ok, %{status: status}} -> {:cancel, status}
      {:error, exception} -> {:error, exception}
    end
  end

  # In Slack's format these three have a meaning: "<!channel>" alerts everyone.
  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end

  defp config, do: Application.get_env(:elxrbb, __MODULE__, [])
end
