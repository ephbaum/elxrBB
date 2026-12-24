defmodule ElxrBB.Repo.Migrations.CreateBoard do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :username, :text, null: false
      add :bio, :text
      add :role, :text, null: false, default: "member"
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # Names that differ only by case are the same name.
    create unique_index(:users, ["lower(username)"], name: :users_username_index)

    create table(:forums) do
      add :name, :text, null: false
      add :slug, :text, null: false
      add :description, :text
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:forums, [:slug])

    create table(:topics) do
      add :forum_id, references(:forums), null: false
      add :user_id, references(:users), null: false
      add :title, :text, null: false
      add :slug, :text, null: false
      add :last_post_id, :bigint
      add :post_count, :integer, null: false, default: 0
      add :view_count, :bigint, null: false, default: 0
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    # A forum page asks for one forum's topics, the most recently posted in first.
    create index(:topics, [:forum_id, :last_post_id])

    create table(:posts) do
      add :topic_id, references(:topics), null: false
      add :user_id, references(:users), null: false
      add :parent_id, :bigint
      add :body, :text, null: false
      add :edited_at, :utc_datetime_usec
      add :deleted_at, :utc_datetime_usec
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:posts, [:topic_id, :id])

    # The parent has to be a post in the same topic, so the key is the pair.
    alter table(:posts) do
      modify :parent_id, references(:posts, with: [topic_id: :topic_id])
    end
  end
end
