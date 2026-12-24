defmodule ElxrBB.Board.Topic do
  @moduledoc """
  A thread of posts inside a forum.

  `:last_post_id` is kept on the topic so a forum page can put busy topics first
  without looking at every post. `:post_count` is the number of posts that are not
  deleted. `ElxrBB.Board` updates both together with the posts, so they are always
  right. `:view_count` arrives in batches and may be a few seconds behind.
  """

  alias ElxrBB.Board.{Slug, Validation}

  @enforce_keys [:title, :slug]
  defstruct [
    :id,
    :forum_id,
    :user_id,
    :title,
    :slug,
    :last_post_id,
    :inserted_at,
    post_count: 0,
    view_count: 0
  ]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          forum_id: pos_integer() | nil,
          user_id: pos_integer() | nil,
          title: String.t(),
          slug: String.t(),
          last_post_id: pos_integer() | nil,
          inserted_at: DateTime.t() | nil,
          post_count: non_neg_integer(),
          view_count: non_neg_integer()
        }

  @doc "Validates `attrs` and builds a topic, deriving the slug from the title."
  @spec new(map()) :: {:ok, t()} | {:error, Validation.errors()}
  def new(attrs) do
    attrs = Validation.take(attrs, [:title])

    errors =
      Validation.required(attrs, :title) ++
        Validation.length(attrs, :title, 3..200)

    with {:ok, attrs} <- Validation.check(errors, attrs) do
      {:ok, struct!(__MODULE__, Map.put(attrs, :slug, Slug.slugify(attrs.title)))}
    end
  end
end
