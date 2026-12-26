defmodule ElxrBBWeb.Unread do
  @moduledoc """
  Keeps `@unread` up to date on every page: how many replies a member has not seen.

  The router runs `on_mount/4` after `ElxrBBWeb.Auth`, which says who the visitor is.
  """

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1]

  alias ElxrBB.Notifications
  alias ElxrBBWeb.NotificationsLive

  def on_mount(:default, _params, _session, %{assigns: %{current_account: nil}} = socket) do
    {:cont, assign(socket, unread: 0)}
  end

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket), do: Notifications.subscribe(socket.assigns.current_account.user_id)
    {:cont, socket |> count() |> attach_hook(:unread, :handle_info, &handle_info/2)}
  end

  # The list of notifications wants this message as well. No other page needs it.
  defp handle_info(:notifications_changed, %{view: NotificationsLive} = socket) do
    {:cont, count(socket)}
  end

  defp handle_info(:notifications_changed, socket), do: {:halt, count(socket)}
  defp handle_info(_message, socket), do: {:cont, socket}

  defp count(socket) do
    assign(socket, unread: Notifications.count_unread(socket.assigns.current_account.user_id))
  end
end
