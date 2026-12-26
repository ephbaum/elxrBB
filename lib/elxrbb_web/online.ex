defmodule ElxrBBWeb.Online do
  @moduledoc """
  Makes every page count as present, and keeps `@online` and `@readers` up to date.

  The router runs `on_mount/4` before each page's own `mount/3`, and after
  `ElxrBBWeb.Auth`, which says who the visitor is.
  """

  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1]

  alias ElxrBB.Presence

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket) do
      Presence.watch()
      Presence.enter(:board, user_id(socket))
    end

    socket =
      socket
      |> assign(place: :board)
      |> count_people()
      |> attach_hook(:online, :handle_info, &handle_info/2)

    {:cont, socket}
  end

  @doc "Also marks the page as being in `place`. `@readers` then counts the people there."
  def enter(socket, place) do
    if connected?(socket), do: Presence.enter(:board, user_id(socket), place)
    socket |> assign(place: place) |> count_people()
  end

  defp user_id(%{assigns: %{current_account: nil}}), do: nil
  defp user_id(%{assigns: %{current_account: account}}), do: account.user_id

  # Someone came or went. The page itself does not need to see this message.
  defp handle_info({_ref, change, {_board, _place, _user_id}, _pids}, socket)
       when change in [:join, :leave] do
    {:halt, count_people(socket)}
  end

  defp handle_info(_message, socket), do: {:cont, socket}

  defp count_people(socket) do
    assign(socket, online: people(:board), readers: people(socket.assigns.place))
  end

  defp people(place) do
    length(Presence.users(:board, place)) + Presence.guests(:board, place)
  end
end
