defmodule ElxrBB.Repo.Migrations.CreateAccounts do
  use Ecto.Migration

  def change do
    create table(:accounts) do
      add :user_id, references(:users), null: false
      add :email, :text, null: false
      add :password_hash, :text
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:accounts, [:user_id])
    create unique_index(:accounts, [:email])

    create table(:links) do
      add :email, :text, null: false
      add :token_hash, :binary, null: false
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:links, [:token_hash])

    create table(:sessions) do
      add :account_id, references(:accounts, on_delete: :delete_all), null: false
      add :token_hash, :binary, null: false
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:sessions, [:token_hash])
    create index(:sessions, [:account_id])
  end
end
