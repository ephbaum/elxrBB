defmodule ElxrBB.Repo.Migrations.AddModeration do
  use Ecto.Migration

  def change do
    alter table(:users), do: add(:suspended_at, :utc_datetime_usec)
    alter table(:topics), do: add(:locked_at, :utc_datetime_usec)
    alter table(:posts), do: add(:deleted_by_id, references(:users))

    # Until now, only authors could delete a post.
    execute "UPDATE posts SET deleted_by_id = user_id WHERE deleted_at IS NOT NULL", ""

    create table(:audit_entries) do
      add :type, :text, null: false
      add :actor_id, references(:users)
      add :user_id, references(:users)
      add :forum_id, references(:forums)
      add :topic_id, references(:topics)
      add :post_id, references(:posts)
      add :role, :text
      add :reason, :text
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # The database refuses to change or remove an entry, whoever asks.
    execute """
            CREATE FUNCTION refuse_change() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN RAISE EXCEPTION 'the audit log cannot be changed'; END $$
            """,
            "DROP FUNCTION refuse_change()"

    execute """
            CREATE TRIGGER audit_entries_are_final BEFORE UPDATE OR DELETE ON audit_entries
            FOR EACH ROW EXECUTE FUNCTION refuse_change()
            """,
            "DROP TRIGGER audit_entries_are_final ON audit_entries"
  end
end
