defmodule ElxrBB.Forums.Vote do
  @moduledoc """
  An up or down vote by one user on one topic or one reply.

  A vote points at exactly one target. That is enforced by a check constraint
  in the database as well as here, so a bug in this module cannot leave a row
  that belongs to both or neither.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias ElxrBB.Accounts.User
  alias ElxrBB.Forums.{Reply, Topic}

  @type t :: %__MODULE__{}
  @type value :: -1 | 1

  @values [-1, 1]

  schema "votes" do
    field :value, :integer

    belongs_to :user, User
    belongs_to :topic, Topic
    belongs_to :reply, Reply

    timestamps(type: :utc_datetime)
  end

  @doc "The two legal vote values."
  @spec values() :: [value()]
  def values, do: @values

  @doc false
  def changeset(vote, attrs) do
    vote
    |> cast(attrs, [:value])
    |> validate_required([:value])
    |> validate_inclusion(:value, @values)
    |> check_constraint(:value, name: :votes_value_is_up_or_down)
    |> check_constraint(:topic_id, name: :votes_have_exactly_one_target)
    |> unique_constraint([:user_id, :topic_id], name: :votes_user_topic_index)
    |> unique_constraint([:user_id, :reply_id], name: :votes_user_reply_index)
    |> assoc_constraint(:user)
  end
end
