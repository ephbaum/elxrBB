defmodule ElxrBB.Repo.Migrations.AddPathsAndSearch do
  use Ecto.Migration

  def up do
    alter table(:posts) do
      add :ancestors, {:array, :bigint}, null: false, default: []
    end

    # Existing replies get their place from the post that they answer.
    execute """
    WITH RECURSIVE placed AS (
      SELECT id, ancestors FROM posts WHERE parent_id IS NULL
      UNION ALL
      SELECT reply.id,
             CASE WHEN cardinality(parent.ancestors) < 8
                  THEN parent.ancestors || parent.id
                  ELSE parent.ancestors
             END
      FROM posts reply JOIN placed parent ON reply.parent_id = parent.id
    )
    UPDATE posts SET ancestors = placed.ancestors FROM placed WHERE posts.id = placed.id
    """

    # PostgreSQL works these columns out by itself, and keeps them right.
    execute """
    ALTER TABLE posts
      ADD path bigint[] NOT NULL GENERATED ALWAYS AS (ancestors || id) STORED,
      ADD search tsvector NOT NULL
        GENERATED ALWAYS AS (to_tsvector('english', body)) STORED
    """

    execute """
    ALTER TABLE topics
      ADD search tsvector NOT NULL
        GENERATED ALWAYS AS (to_tsvector('english', title)) STORED
    """

    # With more statistics, PostgreSQL knows which words are rare.
    execute "ALTER TABLE posts ALTER search SET STATISTICS 1000"

    create index(:posts, [:topic_id, :path])
    create index(:posts, [:search], using: :gin, where: "deleted_at IS NULL")
    create index(:topics, [:search], using: :gin)
    execute "ANALYZE posts"
  end

  def down do
    alter table(:topics), do: remove(:search)

    alter table(:posts) do
      remove :search
      remove :path
      remove :ancestors
    end
  end
end
