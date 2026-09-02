defmodule ElxrBB.Forums.Topic do
  use Ecto.Schema
  import Ecto.Changeset

  alias ElxrBB.Accounts.User
  alias ElxrBB.Forums.{Forum, Reply, Vote}

  @type t :: %__MODULE__{}

  schema "topics" do
    field :title, :string
    field :body, :string

    # Populated by the list queries in ElxrBB.Forums; not database columns.
    field :replies_count, :integer, virtual: true
    field :last_posted_at, :utc_datetime, virtual: true
    field :score, :integer, virtual: true, default: 0
    field :user_vote, :integer, virtual: true

    belongs_to :forum, Forum
    belongs_to :user, User
    has_many :replies, Reply
    has_many :votes, Vote

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(topic, attrs) do
    topic
    |> cast(attrs, [:title, :body])
    |> update_change(:title, &trim/1)
    |> validate_required([:title, :body])
    |> validate_length(:title, min: 3, max: 200)
    |> validate_length(:body, min: 1, max: 20_000)
    |> assoc_constraint(:forum)
    |> assoc_constraint(:user)
  end

  # `update_change/3` runs whenever the field is cast, including when it is
  # cast to nil, so trimming has to tolerate that and let `validate_required`
  # report the error.
  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)
end
