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

# Jobs wait in the database until a test runs them, and requests go to the test.
config :elxrbb, Oban, testing: :manual

config :elxrbb, ElxrBB.ChatRoom,
  url: "http://chat.test/secret",
  plug: {Req.Test, ElxrBB.ChatRoom}

# The tests call the endpoint directly, without opening a port.
config :elxrbb, ElxrBBWeb.Endpoint,
  server: false,
  secret_key_base: String.duplicate("not a secret ", 5)

config :logger, level: :warning
