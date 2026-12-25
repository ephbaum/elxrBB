defmodule ElxrBBWeb.ProxyTest do
  use ElxrBBWeb.ConnCase, async: true

  import Plug.Conn, only: [put_req_header: 3]

  alias ElxrBBWeb.ClientIP

  defp ip(conn, header), do: conn |> put_req_header("x-forwarded-for", header) |> ClientIP.get()

  test "the visitor's address is the one that the proxy added last", %{conn: conn} do
    assert ip(conn, "203.0.113.7") == {203, 0, 113, 7}
    assert ip(conn, "1.2.3.4, 203.0.113.7") == {203, 0, 113, 7}
  end

  test "without a proxy, it is the address of the connection", %{conn: conn} do
    assert ClientIP.get(conn) == conn.remote_ip
    assert ip(conn, "nonsense") == conn.remote_ip
  end

  test "all addresses of one IPv6 network count as one", %{conn: conn} do
    assert ip(conn, "2001:db8:1:2::1") == ip(conn, "2001:db8:1:2:ffff::9")
    assert ip(conn, "2001:db8:1:2::1") != ip(conn, "2001:db8:1:3::1")
  end

  test "pages see it too", %{conn: conn} do
    from = &put_req_header(conn, "x-forwarded-for", &1)
    search = fn conn -> conn |> live("/search?q=nowhere") |> elem(2) end

    for _ <- 1..121, do: search.(from.("203.0.113.8"))
    assert search.(from.("203.0.113.9")) =~ "Nothing was found"
  end

  test "the health check answers without a page", %{conn: conn} do
    assert conn |> get("/health") |> response(200) == "ok"
  end
end
