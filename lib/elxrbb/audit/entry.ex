defmodule ElxrBB.Audit.Entry do
  @moduledoc "One thing that a moderator or an admin did."

  use Ecto.Schema

  import Ecto.Changeset
  import ElxrBB.Board.Validation

  alias ElxrBB.Board.{Forum, Post, Topic, User}

  @types [
    :forum_created,
    :post_deleted,
    :topic_locked,
    :topic_unlocked,
    :user_suspended,
    :user_restored,
    :role_changed
  ]

  @need_reason [:post_deleted, :user_suspended]

  @type t :: %__MODULE__{}

  schema "audit_entries" do
    field :type, Ecto.Enum, values: @types
    belongs_to :actor, User
    belongs_to :user, User
    belongs_to :forum, Forum
    belongs_to :topic, Topic
    belongs_to :post, Post
    field :role, Ecto.Enum, values: [:member, :moderator, :admin]
    field :reason, :string
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def types, do: @types

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [:reason])
    |> clean_text([:reason])
    |> validate_length(:reason, max: 500)
    |> then(&if entry.type in @need_reason, do: validate_required(&1, [:reason]), else: &1)
  end
end
