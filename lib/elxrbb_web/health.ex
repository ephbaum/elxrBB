defmodule ElxrBBWeb.Health do
  @moduledoc """
  Answers `/health`, so that the proxy knows whether this node can serve visitors.
  """

  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%{path_info: ["health"]} = conn, _opts) do
    case ElxrBB.Repo.query("SELECT 1", [], timeout: 1_000, log: false) do
      {:ok, _result} -> conn |> send_resp(200, "ok") |> halt()
      {:error, _reason} -> conn |> send_resp(503, "no database") |> halt()
    end
  end

  def call(conn, _opts), do: conn
end
