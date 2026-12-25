defmodule ElxrBBWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :elxrbb

  # The session is a signed cookie: visitors can read it but not change it.
  @session_options [
    store: :cookie,
    key: "_elxrbb_key",
    signing_salt: "board session",
    same_site: "Lax",
    # On a real server, the browser sends the cookie only over HTTPS.
    secure: Mix.env() == :prod,
    max_age: 14 * 24 * 60 * 60
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [:peer_data, :x_headers, session: @session_options]]

  plug ElxrBBWeb.Health

  # Our own files, and the scripts that come with Phoenix.
  plug Plug.Static, at: "/", from: :elxrbb, only: ~w(app.css app.js)
  plug Plug.Static, at: "/vendor", from: {:phoenix, "priv/static"}, only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/vendor",
    from: {:phoenix_live_view, "priv/static"},
    only: ~w(phoenix_live_view.min.js)

  plug Plug.Static, at: "/vendor", from: {:phoenix_html, "priv/static"}, only: ~w(phoenix_html.js)

  if code_reloading?, do: plug(Phoenix.CodeReloader)

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint], log: {__MODULE__, :log_level, []}
  plug Plug.Parsers, parsers: [:urlencoded], length: 100_000
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ElxrBBWeb.Router

  @doc "Keeps sign-in links out of the log, because a link is as good as a password."
  def log_level(%{path_info: ["sign-in", _token]}), do: false
  def log_level(_conn), do: :info
end
