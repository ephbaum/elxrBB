defmodule ElxrBBWeb.AuditLive do
  @moduledoc "What moderators and admins did. Only they can read it."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Audit
  alias ElxrBB.Audit.Entry

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Audit log", entries: Audit.list())}
  end

  defp say(%Entry{type: type} = entry) do
    case type do
      :forum_created -> "opened the forum “#{entry.forum.name}”"
      :post_deleted -> "removed a post by #{entry.user.username} in “#{entry.topic.title}”"
      :topic_locked -> "locked “#{entry.topic.title}”"
      :topic_unlocked -> "unlocked “#{entry.topic.title}”"
      :user_suspended -> "suspended #{entry.user.username}"
      :user_restored -> "restored #{entry.user.username}"
      :role_changed -> "changed the role of #{entry.user.username} to #{entry.role}"
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Audit log</h1>
      <p :if={@entries == []}>Nobody has done anything yet.</p>
      <ul class="cards">
        <li :for={entry <- @entries} id={"entry-#{entry.id}"}>
          <strong>{if entry.actor, do: entry.actor.username, else: "The system"}</strong>
          {say(entry)} <.time at={entry.inserted_at} />
          <p :if={entry.reason}>Reason: {entry.reason}</p>
        </li>
      </ul>
    </Layouts.app>
    """
  end
end
