defmodule ElxrBBWeb.ClientIP do
  @moduledoc """
  Finds out which address a visitor comes from.

  In production, every connection comes from the proxy, which writes the address of
  the visitor into the `x-forwarded-for` header. Anybody can send that header, so this
  can only be trusted because the proxy replaces it, and because nobody can reach the
  application without going through the proxy.
  """

  import Phoenix.LiveView, only: [get_connect_info: 2]

  @type t :: :inet.ip_address() | {:net, tuple()} | nil

  @spec get(Plug.Conn.t() | Phoenix.LiveView.Socket.t()) :: t()
  def get(%Plug.Conn{} = conn), do: find(conn.req_headers, conn.remote_ip)

  # Only `mount` can call this.
  def get(%Phoenix.LiveView.Socket{} = socket) do
    peer = get_connect_info(socket, :peer_data)
    find(get_connect_info(socket, :x_headers) || [], peer && peer.address)
  end

  defp find(headers, peer) do
    with {_name, value} <- List.keyfind(headers, "x-forwarded-for", 0),
         last = value |> String.split(",") |> List.last() |> String.trim(),
         {:ok, ip} <- :inet.parse_strict_address(String.to_charlist(last)) do
      network(ip)
    else
      _ -> peer && network(peer)
    end
  end

  # One IPv6 customer gets at least 2^64 addresses. They count as one.
  defp network({a, b, c, d, _, _, _, _}), do: {:net, {a, b, c, d}}
  defp network(ip), do: ip
end
