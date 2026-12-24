import Config

# Only this computer can reach the server, so the secret does not need to be one.
config :elxrbb, ElxrBBWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: String.to_integer(System.get_env("PORT", "4000"))],
  code_reloader: true,
  secret_key_base: String.duplicate("not a secret ", 5)
