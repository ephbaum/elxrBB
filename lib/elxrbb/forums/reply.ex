defmodule ElxrBB.Forums.Reply do
  use Ecto.Schema
  import Ecto.Changeset

  alias ElxrBB.Accounts.User
  alias ElxrBB.Forums.{Topic, Vote}

  @type t :: %__MODULE__{}

  # Deepest a reply may be nested. Kept in sync with the check constraint in
  # the add_threading_to_replies migration.
  @max_depth 5

  schema "replies" do
    field :body, :string
    field :depth, :integer, default: 0

    # Filled in by ElxrBB.Forums when a thread is loaded; not columns.
    field :score, :integer, virtual: true, default: 0
    field :user_vote, :integer, virtual: true
    field :descendants_count, :integer, virtual: true, default: 0
    field :children, {:array, :map}, virtual: true, default: []

    belongs_to :topic, Topic
    belongs_to :user, User
    belongs_to :parent, __MODULE__
    has_many :children_replies, __MODULE__, foreign_key: :parent_id
    has_many :votes, Vote

    timestamps(type: :utc_datetime)
  end

  @doc "Deepest nesting level a reply may occupy. Top-level replies are 0."
  @spec max_depth() :: non_neg_integer()
  def max_depth, do: @max_depth

  @doc false
  def changeset(reply, attrs) do
    reply
    |> cast(attrs, [:body])
    |> validate_required([:body])
    |> validate_length(:body, min: 1, max: 20_000)
    |> validate_number(:depth, greater_than_or_equal_to: 0, less_than_or_equal_to: @max_depth)
    |> assoc_constraint(:topic)
    |> assoc_constraint(:user)
    |> assoc_constraint(:parent)
    |> check_constraint(:depth, name: :replies_depth_within_bounds)
    |> check_constraint(:parent_id, name: :replies_depth_matches_parent)
  end
end
