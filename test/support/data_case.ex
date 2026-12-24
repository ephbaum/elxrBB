defmodule ElxrBB.DataCase do
  @moduledoc """
  The setup for tests that use the database.

  Each test runs in a transaction that is never committed, so the database is empty
  again for the next one.
  """

  use ExUnit.CaseTemplate

  alias Ecto.Adapters.SQL.Sandbox

  using do
    quote do
      use Oban.Testing, repo: ElxrBB.Repo

      import ElxrBB.DataCase
    end
  end

  setup tags do
    start_sandbox(tags)
  end

  def start_sandbox(tags) do
    owner = Sandbox.start_owner!(ElxrBB.Repo, shared: not tags[:async])
    on_exit(fn -> Sandbox.stop_owner(owner) end)
  end

  @doc "Turns the errors of a changeset into a map from each field to its messages."
  def errors_on({:error, %Ecto.Changeset{} = changeset}) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r/%{(\w+)}/, message, fn _, key ->
        to_string(opts[String.to_existing_atom(key)])
      end)
    end)
  end
end
