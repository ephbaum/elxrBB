defmodule ElxrBB.Repo.Migrations.LetMembersLeave do
  use Ecto.Migration

  def change do
    alter table(:users), do: add(:deleted_at, :utc_datetime_usec)
  end
end
