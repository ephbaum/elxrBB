defmodule ElxrBB.Forums.Reply do
  use Ecto.Schema
  import Ecto.Changeset

  alias ElxrBB.Accounts.User
  alias ElxrBB.Forums.Topic

  @type t :: %__MODULE__{}

  schema "replies" do
    field :body, :string

    belongs_to :topic, Topic
    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(reply, attrs) do
    reply
    |> cast(attrs, [:body])
    |> validate_required([:body])
    |> validate_length(:body, min: 1, max: 20_000)
    |> assoc_constraint(:topic)
    |> assoc_constraint(:user)
  end
end
