import Config

config :elxrbb, ecto_repos: [ElxrBB.Repo]

# Jobs are kept in the database. Finished ones are deleted after a week, and a job
# whose server disappeared while it ran is started again.
config :elxrbb, Oban,
  repo: ElxrBB.Repo,
  queues: [chat: 1],
  pruner: [max_age: {7, :days}],
  lifeline: [rescue_after: {5, :minutes}]

config :elxrbb, ElxrBBWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  render_errors: [formats: [html: ElxrBBWeb.ErrorHTML], layout: false],
  pubsub_server: ElxrBB.PubSub,
  live_view: [signing_salt: "a page is a process"]

# Elixir can read and write JSON by itself.
config :phoenix, :json_library, JSON

import_config "#{config_env()}.exs"
