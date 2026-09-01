defmodule ElxrBB.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :elxrbb,
      version: @version,
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      name: "elxrBB",
      docs: [main: "readme", extras: ["README.md", "ARCHITECTURE.md"]]
    ]
  end

  # `mix check` runs the test suite, so the whole alias belongs in :test --
  # which also means `compile --warnings-as-errors` covers test/support, not
  # just lib.
  def cli do
    [preferred_envs: [check: :test]]
  end

  def application do
    [
      mod: {ElxrBB.Application, []},
      extra_applications: [:logger, :crypto]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # The core is deliberately dependency-free: everything here is OTP.
  # The web layer (Phoenix/LiveView) is a separate application that depends
  # on this one -- see ARCHITECTURE.md.
  defp deps do
    []
  end

  defp aliases do
    [
      # Mirrors .github/workflows/ci.yml, so a green `mix check` locally means
      # a green build.
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "test --include distributed"
      ]
    ]
  end
end
