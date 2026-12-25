defmodule ElxrBB.MixProject do
  use Mix.Project

  def project do
    [
      app: :elxrbb,
      version: "0.1.0",
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      listeners: [Phoenix.CodeReloader],
      aliases: aliases(),
      deps: deps()
    ]
  end

  # "mix check" ends by running tests, so the whole alias runs in the test
  # environment.
  def cli do
    [preferred_envs: [check: :test]]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger],
      mod: {ElxrBB.Application, []}
    ]
  end

  # Code that only the tests need.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp aliases do
    [
      setup: ["deps.get", "ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "test --include cluster"
      ]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:phoenix, "~> 1.8"},
      {:phoenix_live_view, "~> 1.2"},
      {:bandit, "~> 1.5"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, "~> 0.20"},
      {:oban, "~> 2.24"},
      {:req, "~> 0.7"},
      {:swoosh, "~> 1.19"},
      {:gen_smtp, "~> 1.3"},
      {:dns_cluster, "~> 0.2"},
      {:pbkdf2_elixir, "~> 2.3"},
      {:phoenix_ecto, "~> 4.6"},
      {:lazy_html, "~> 0.1", only: :test}
    ]
  end
end
