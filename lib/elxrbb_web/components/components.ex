defmodule ElxrBBWeb.Components do
  @moduledoc "The pieces that pages are built from."

  use ElxrBBWeb, :html

  alias ElxrBB.Board.{Event, Server}

  @doc "Shows a time, in a form that both people and programs can read."
  attr :at, DateTime, required: true

  def time(assigns) do
    ~H"""
    <time datetime={DateTime.to_iso8601(@at)}>{Calendar.strftime(@at, "%-d %b %Y, %H:%M")} UTC</time>
    """
  end

  @doc "Shows threads as nested lists. Each thread shows its replies with this same function."
  attr :threads, :list, required: true

  def threads(assigns) do
    ~H"""
    <ol :if={@threads != []} class="threads">
      <li :for={%{post: post, replies: replies} <- @threads}>
        <article id={"post-#{post.id}"}>
          <p :if={post.deleted_at} class="deleted">This post was deleted.</p>
          <div :if={!post.deleted_at}>
            <p class="meta">
              <strong>{username(post.user_id)}</strong>
              <.time at={post.inserted_at} />
              <span :if={post.edited_at}>(edited)</span>
            </p>
            <p class="body">{post.body}</p>
          </div>
        </article>
        <.threads threads={replies} />
      </li>
    </ol>
    """
  end

  @doc "Says in words what happened."
  @spec describe(Event.t()) :: String.t()
  def describe(%Event{} = event) do
    who = username(event.actor_id)

    case event.type do
      :user_joined -> "#{who} joined"
      :forum_created -> "The forum “#{event.record.name}” opened"
      :topic_started -> "#{who} started “#{event.record.title}”"
      :reply_posted -> "#{who} replied in “#{title(event.topic_id)}”"
      :post_edited -> "#{who} edited a post in “#{title(event.topic_id)}”"
      :post_deleted -> "#{who} deleted a post in “#{title(event.topic_id)}”"
    end
  end

  @doc "Writes a number with its noun: `1 post`, `2 posts`."
  @spec count(non_neg_integer(), String.t()) :: String.t()
  def count(1, noun), do: "1 #{noun}"
  def count(n, noun), do: "#{n} #{noun}s"

  @spec username(pos_integer() | nil) :: String.t()
  def username(id) do
    case Server.fetch_user(:board, id) do
      {:ok, user} -> user.username
      {:error, _reason} -> "someone"
    end
  end

  # An event may come from another node, whose records are not in our store.
  defp title(topic_id) do
    case Server.fetch_topic(:board, topic_id) do
      {:ok, topic} -> topic.title
      {:error, _reason} -> "another topic"
    end
  end
end
