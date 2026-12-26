import Config

# The proxy speaks HTTPS with the visitors, and plain HTTP with us. It says in a header
# which one the visitor used. Phoenix sends those who used HTTP to HTTPS, and tells
# browsers to remember that.
config :elxrbb, ElxrBBWeb.Endpoint,
  force_ssl: [
    rewrite_on: [:x_forwarded_proto],
    exclude: [paths: ["/health"]]
  ]

config :elxrbb, ElxrBB.Mailer, adapter: Swoosh.Adapters.SMTP
config :swoosh, local: false

config :logger, level: :info
