import Config

# The tests call the endpoint directly, without opening a port.
config :elxrbb, ElxrBBWeb.Endpoint,
  server: false,
  secret_key_base: String.duplicate("not a secret ", 5)

config :logger, level: :warning
