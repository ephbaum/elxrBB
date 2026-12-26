import Config

config :elxrbb, ecto_repos: [ElxrBB.Repo]

# Jobs are kept in the database. Finished ones are deleted after a week, and a job
# whose server disappeared while it ran is started again.
config :elxrbb, Oban,
  repo: ElxrBB.Repo,
  queues: [chat: 1, email: 5, cleanup: 1],
  cron: [crontab: [{"@daily", ElxrBB.Accounts.Cleanup}]],
  pruner: [max_age: {7, :days}],
  lifeline: [rescue_after: {5, :minutes}]

# Emails are kept in memory, to read at /dev/mailbox.
config :elxrbb, ElxrBB.Mailer, adapter: Swoosh.Adapters.Local
config :elxrbb, ElxrBB.Accounts.SignInEmail, from: {"elxrBB", "forum@localhost"}
config :swoosh, :api_client, Swoosh.ApiClient.Req

# How slow it is to hash a password. This is what OWASP recommends for SHA-512.
config :pbkdf2_elixir, rounds: 220_000

config :elxrbb, ElxrBBWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  render_errors: [formats: [html: ElxrBBWeb.ErrorHTML], layout: false],
  pubsub_server: ElxrBB.PubSub,
  live_view: [signing_salt: "a page is a process"]

# Elixir can read and write JSON by itself.
config :phoenix, :json_library, JSON

# These never appear in the log.
config :phoenix, :filter_parameters, ["password", "token"]

import_config "#{config_env()}.exs"
