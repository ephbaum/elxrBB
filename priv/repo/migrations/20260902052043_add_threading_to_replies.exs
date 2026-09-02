defmodule ElxrBB.Repo.Migrations.AddThreadingToReplies do
  use Ecto.Migration

  # Deepest a reply may be nested. Kept in sync with
  # ElxrBB.Forums.Reply.max_depth/0.
  @max_depth 5

  def change do
    alter table(:replies) do
      # Deleting a reply deletes the subtree hanging off it. PostgreSQL walks
      # the self-reference for us; there is no recursion in application code.
      add :parent_id, references(:replies, on_delete: :delete_all)

      # Denormalized so the context can reject an over-deep reply with one
      # read instead of walking the ancestor chain.
      add :depth, :integer, null: false, default: 0
    end

    create index(:replies, [:parent_id])

    create constraint(:replies, :replies_depth_within_bounds,
             check: "depth >= 0 AND depth <= #{@max_depth}"
           )

    # A top-level reply has no parent; a nested one does. Nothing else is
    # coherent, and without this a bad write could hide a whole subtree.
    create constraint(:replies, :replies_depth_matches_parent,
             check: "(depth = 0) = (parent_id IS NULL)"
           )
  end
end
