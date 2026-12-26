import Config

# This file is read when the application starts, not when it is compiled.
#
# Anyone who knows the address of the chat room can post there, so it is a secret
# and comes from the environment.
if config_env() != :test do
  config :elxrbb, ElxrBB.ChatRoom, url: System.get_env("CHAT_URL")
end

if config_env() == :prod do
  host = System.fetch_env!("HOST")
  smtp_host = System.fetch_env!("SMTP_HOST")

  config :elxrbb, ElxrBB.Repo,
    url: System.fetch_env!("DATABASE_URL"),
    ssl: System.get_env("DATABASE_SSL") == "true",
    pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))

  config :elxrbb, ElxrBBWeb.Endpoint,
    server: true,
    url: [scheme: "https", host: host, port: 443],
    http: [ip: {0, 0, 0, 0}, port: 4000],
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE")

  # Without TLS, anyone on the way could read the sign-in links.
  config :elxrbb, ElxrBB.Mailer,
    from: {"elxrBB", System.fetch_env!("MAIL_FROM")},
    relay: smtp_host,
    port: String.to_integer(System.get_env("SMTP_PORT", "587")),
    username: System.get_env("SMTP_USERNAME", ""),
    password: System.get_env("SMTP_PASSWORD", ""),
    auth: if(System.get_env("SMTP_USERNAME", "") == "", do: :never, else: :always),
    tls: if(System.get_env("SMTP_TLS") == "never", do: :never, else: :always),
    tls_options: [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      server_name_indication: String.to_charlist(smtp_host),
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ],
      depth: 5
    ]

  # The name that leads to all nodes.
  config :elxrbb, :cluster, System.get_env("CLUSTER_NAME")
end
