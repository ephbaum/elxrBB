defmodule ElxrBBWeb.NotificationsLive do
  @moduledoc "The replies to a member."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Notifications

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Replies") |> load()}
  end

  @impl true
  def handle_info(:notifications_changed, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("mark_read", _params, socket) do
    Notifications.mark_read(socket.assigns.current_account.user_id)
    {:noreply, socket}
  end

  defp load(socket) do
    assign(socket, notifications: Notifications.list(socket.assigns.current_account.user_id))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Replies to you</h1>
      <p :if={@notifications == []}>Nobody has replied to you yet.</p>
      <button :if={@unread > 0} phx-click="mark_read">Mark all as read</button>
      <ul class="cards">
        <li
          :for={%{post: post} = notification <- @notifications}
          id={"notification-#{notification.id}"}
        >
          <strong :if={!notification.read_at}>New:</strong>
          {post.user.username} in
          <.link href={~p"/topics/#{post.topic}?#{[from: post.id]}" <> "#post-#{post.id}"}>
            {post.topic.title}
          </.link>
          <.time at={post.inserted_at} />
        </li>
      </ul>
    </Layouts.app>
    """
  end
end
