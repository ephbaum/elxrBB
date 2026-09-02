defmodule ElxrBB.Repo.Migrations.CreateReplies do
  use Ecto.Migration

  def change do
    create table(:replies) do
      add :body, :text, null: false
      add :topic_id, references(:topics, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    # Replies are read oldest first within a topic, and counted per topic.
    create index(:replies, [:topic_id, "inserted_at ASC"])
    create index(:replies, [:user_id])
  end
end
