import Config

# The sandbox undoes everything that a test wrote.
config :elxrbb, ElxrBB.Repo,
  hostname: "localhost",
  username: "postgres",
  password: "postgres",
  database: "elxrbb_test",
  pool: Ecto.Adapters.SQL.Sandbox

# The application's own counter must not save while no test lets it use the database.
config :elxrbb, ElxrBB.Board.Views, interval: :timer.hours(1)

# The tests call the endpoint directly, without opening a port.
config :elxrbb, ElxrBBWeb.Endpoint,
  server: false,
  secret_key_base: String.duplicate("not a secret ", 5)

config :logger, level: :warning
