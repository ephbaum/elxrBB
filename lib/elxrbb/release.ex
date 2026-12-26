defmodule ElxrBB.Release do
  @moduledoc """
  Tasks for a server, where there is no Mix.

      bin/elxrbb eval "ElxrBB.Release.migrate()"
  """

  @app :elxrbb

  @doc "Brings the database up to date. Only one node at a time can do this."
  @spec migrate() :: :ok
  def migrate, do: with_repos(&Ecto.Migrator.run(&1, :up, all: true))

  @doc "Undoes the migrations that are newer than `version`."
  @spec rollback(pos_integer()) :: :ok
  def rollback(version), do: with_repos(&Ecto.Migrator.run(&1, :down, to_exclusive: version))

  # Starts only the database connection, and not the forum.
  defp with_repos(fun) do
    {:ok, _apps} = Application.ensure_all_started(:ssl)
    :ok = Application.ensure_loaded(@app)

    for repo <- Application.fetch_env!(@app, :ecto_repos) do
      {:ok, _result, _apps} = Ecto.Migrator.with_repo(repo, fun)
    end

    :ok
  end
end
