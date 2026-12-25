defmodule ElxrBB.Board.Topic do
  @moduledoc """
  A thread of posts inside a forum.

  `:last_post_id` is kept on the topic so a forum page can put busy topics first
  without looking at every post. `:post_count` is the number of posts that are not
  deleted. `ElxrBB.Board` updates both together with the posts, so they are always
  right. `:view_count` arrives in batches and may be a few seconds behind.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import ElxrBB.Board.Validation

  @type t :: %__MODULE__{}

  schema "topics" do
    belongs_to :forum, ElxrBB.Board.Forum
    belongs_to :user, ElxrBB.Board.User
    field :title, :string
    field :slug, :string
    field :last_post_id, :integer
    field :post_count, :integer, default: 0
    field :view_count, :integer, default: 0
    field :locked_at, :utc_datetime_usec
    field :search, :string, load_in_query: false, writable: :never
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc "Checks `attrs` for a new topic, and derives the slug from the title."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(topic, attrs) do
    topic
    |> cast(attrs, [:title])
    |> clean_text([:title])
    |> validate_required([:title])
    |> validate_length(:title, min: 3, max: 200)
    |> put_slug(:title)
  end
end
