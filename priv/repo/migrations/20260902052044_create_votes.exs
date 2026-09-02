defmodule ElxrBB.Repo.Migrations.CreateVotes do
  use Ecto.Migration

  def change do
    create table(:votes) do
      add :value, :integer, null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :topic_id, references(:topics, on_delete: :delete_all)
      add :reply_id, references(:replies, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create constraint(:votes, :votes_value_is_up_or_down, check: "value IN (-1, 1)")

    # Exactly one target. On booleans, PostgreSQL's `<>` is exclusive or.
    create constraint(:votes, :votes_have_exactly_one_target,
             check: "(topic_id IS NULL) <> (reply_id IS NULL)"
           )

    # One vote per user per post. Partial indexes, because the other column is
    # NULL on each row and NULLs do not collide in a plain unique index.
    create unique_index(:votes, [:user_id, :topic_id],
             where: "topic_id IS NOT NULL",
             name: :votes_user_topic_index
           )

    create unique_index(:votes, [:user_id, :reply_id],
             where: "reply_id IS NOT NULL",
             name: :votes_user_reply_index
           )

    create index(:votes, [:topic_id])
    create index(:votes, [:reply_id])
  end
end
