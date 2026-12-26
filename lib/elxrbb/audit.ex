defmodule ElxrBB.Audit do
  @moduledoc """
  The record of what moderators and admins did, and why.
  """

  import Ecto.Query

  alias ElxrBB.Audit.Entry
  alias ElxrBB.Board.{Event, Post, User}
  alias ElxrBB.Repo

  @doc """
  Writes an event down, if somebody used a power that members do not have.

  Call this inside the transaction that makes the change. If the entry cannot be
  saved, for example because the reason is missing, then nothing else is either.
  """
  @spec record(Event.t()) :: {:ok, Entry.t() | nil} | {:error, Ecto.Changeset.t()}
  def record(%Event{} = event) do
    if power_used?(event), do: insert(event), else: {:ok, nil}
  end

  defp power_used?(%Event{type: :post_deleted} = event),
    do: event.actor_id != event.record.user_id

  # Forums that come from the seeds or from `iex` have no actor.
  defp power_used?(%Event{type: :forum_created, actor: nil}), do: false
  defp power_used?(%Event{type: type}), do: type in Entry.types()

  defp insert(event) do
    %Entry{
      type: event.type,
      actor_id: event.actor_id,
      forum_id: event.forum_id,
      topic_id: event.topic_id
    }
    |> Map.merge(about(event.record))
    |> Entry.changeset(%{reason: event.reason})
    |> Repo.insert()
  end

  defp about(%User{} = user), do: %{user_id: user.id, role: user.role}
  defp about(%Post{} = post), do: %{user_id: post.user_id, post_id: post.id}
  defp about(_record), do: %{}

  @doc "Lists the latest entries, newest first."
  @spec list() :: [Entry.t()]
  def list do
    Repo.all(
      from e in Entry,
        order_by: [desc: e.id],
        limit: 100,
        preload: [:actor, :user, :forum, :topic]
    )
  end
end
