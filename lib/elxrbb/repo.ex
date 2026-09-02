defmodule ElxrBB.Repo do
  use Ecto.Repo,
    otp_app: :elxrbb,
    adapter: Ecto.Adapters.Postgres
end
