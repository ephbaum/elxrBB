defmodule ElxrBB.Repo.Migrations.CreateForums do
  use Ecto.Migration

  def change do
    create table(:forums) do
      add :name, :string, null: false
      add :description, :text, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:forums, ["lower(name)"], name: :forums_lower_name_index)
  end
end
