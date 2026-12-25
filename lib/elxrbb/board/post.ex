defmodule ElxrBB.Board.Post do
  @moduledoc """
  One message in a topic.

  `:parent_id` is the post that this one answers, or `nil` if it answers the topic.
  A deleted post stays on the board with `:deleted_at` set, so that the replies to
  it still have a place.

  `:ancestors` holds the ids of the posts above this one, from the top. With its own
  id at the end it is the `path`, and posts that are sorted by path are in the order
  in which people read them. Replies stop moving to the right after 8 levels.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import ElxrBB.Board.Validation

  @type t :: %__MODULE__{}

  schema "posts" do
    belongs_to :topic, ElxrBB.Board.Topic
    belongs_to :user, ElxrBB.Board.User
    belongs_to :parent, __MODULE__
    field :body, :string
    field :ancestors, {:array, :integer}, default: []
    # PostgreSQL fills these in. They are for queries, and are not loaded.
    field :path, {:array, :integer}, load_in_query: false, writable: :never
    field :search, :string, load_in_query: false, writable: :never
    field :edited_at, :utc_datetime_usec
    field :deleted_at, :utc_datetime_usec
    belongs_to :deleted_by, ElxrBB.Board.User
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc "Checks `attrs` for a new post."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(post, attrs) do
    post
    |> cast(attrs, [:parent_id])
    |> put_body(attrs)
    |> foreign_key_constraint(:parent_id, message: "is not a post in this topic")
  end

  @max_depth 8

  @doc "Puts a new post below the one that it answers."
  @spec put_under(Ecto.Changeset.t(), t()) :: Ecto.Changeset.t()
  def put_under(changeset, parent) do
    ancestors =
      if length(parent.ancestors) < @max_depth,
        do: path(parent),
        else: parent.ancestors

    put_change(changeset, :ancestors, ancestors)
  end

  @spec path(t()) :: [pos_integer()]
  def path(post), do: post.ancestors ++ [post.id]

  @doc "Checks `attrs` for a change to the body. Nothing else can be edited."
  @spec edit(t(), map()) :: Ecto.Changeset.t()
  def edit(post, attrs) do
    post |> put_body(attrs) |> put_change(:edited_at, DateTime.utc_now())
  end

  @doc "Marks the post as deleted by `user`. The text is kept, for moderators."
  @spec delete(t(), ElxrBB.Board.User.t()) :: Ecto.Changeset.t()
  def delete(post, user) do
    change(post, deleted_at: DateTime.utc_now(), deleted_by_id: user.id)
  end

  @doc "Returns the post as readers may see it: a deleted one has no text."
  @spec redact(t()) :: t()
  def redact(%__MODULE__{deleted_at: nil} = post), do: post
  def redact(post), do: %{post | body: nil}

  defp put_body(post, attrs) do
    post
    |> cast(attrs, [:body])
    |> clean_text([:body])
    |> validate_required([:body])
    |> validate_length(:body, max: 20_000)
  end
end
