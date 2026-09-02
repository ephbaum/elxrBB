defmodule ElxrBB.Repo.Migrations.AddProfileFieldsToUsers do
  use Ecto.Migration

  def up do
    alter table(:users) do
      add :username, :string, size: 30
      add :bio, :text
    end

    # Any accounts created before this migration get a placeholder derived from
    # their id; they can rename themselves from the settings page.
    execute "UPDATE users SET username = 'user' || id WHERE username IS NULL"

    alter table(:users) do
      modify :username, :string, size: 30, null: false
    end

    # Usernames are displayed as typed but must be unique case-insensitively,
    # so the constraint lives on a functional index rather than the column.
    create unique_index(:users, ["lower(username)"], name: :users_lower_username_index)
  end

  def down do
    drop index(:users, ["lower(username)"], name: :users_lower_username_index)

    alter table(:users) do
      remove :username
      remove :bio
    end
  end
end
