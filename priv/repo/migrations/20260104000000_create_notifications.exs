defmodule ElxrBB.Repo.Migrations.CreateNotifications do
  use Ecto.Migration

  def change do
    create table(:notifications) do
      add :user_id, references(:users), null: false
      add :post_id, references(:posts), null: false
      add :read_at, :utc_datetime_usec
      add :emailed_at, :utc_datetime_usec
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # A person hears about a post once. This also finds a person's notifications.
    create unique_index(:notifications, [:user_id, :post_id])

    alter table(:accounts) do
      add :email_replies, :boolean, null: false, default: true
    end
  end
end
