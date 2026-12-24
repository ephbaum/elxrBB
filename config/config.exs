import Config

config :elxrbb, ecto_repos: [ElxrBB.Repo]

config :elxrbb, ElxrBBWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  render_errors: [formats: [html: ElxrBBWeb.ErrorHTML], layout: false],
  pubsub_server: ElxrBB.PubSub,
  live_view: [signing_salt: "a page is a process"]

# Elixir can read and write JSON by itself.
config :phoenix, :json_library, JSON

import_config "#{config_env()}.exs"
