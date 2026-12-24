defmodule ElxrBBWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :elxrbb

  # The session is a signed cookie: visitors can read it but not change it.
  @session_options [
    store: :cookie,
    key: "_elxrbb_key",
    signing_salt: "board session",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  # Our own files, and the two scripts that come with Phoenix.
  plug Plug.Static, at: "/", from: :elxrbb, only: ~w(app.css app.js)
  plug Plug.Static, at: "/vendor", from: {:phoenix, "priv/static"}, only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/vendor",
    from: {:phoenix_live_view, "priv/static"},
    only: ~w(phoenix_live_view.min.js)

  if code_reloading?, do: plug(Phoenix.CodeReloader)

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ElxrBBWeb.Router
end
