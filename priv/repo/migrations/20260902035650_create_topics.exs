defmodule ElxrBB.Repo.Migrations.CreateTopics do
  use Ecto.Migration

  def change do
    create table(:topics) do
      add :title, :string, null: false
      add :body, :text, null: false
      add :forum_id, references(:forums, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    # Forum pages list topics newest first, so index the pair rather than the
    # foreign key alone.
    create index(:topics, [:forum_id, "inserted_at DESC"])
    create index(:topics, [:user_id])
  end
end
