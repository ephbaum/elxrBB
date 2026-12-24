defmodule ElxrBB.Board.Topic do
  @moduledoc """
  A thread of posts inside a forum.

  `:last_post_id` is kept on the topic so a forum page can put busy topics first
  without looking at every post. `ElxrBB.Board` updates it with each new post.
  """

  alias ElxrBB.Board.{Slug, Validation}

  @enforce_keys [:title, :slug]
  defstruct [:id, :forum_id, :user_id, :title, :slug, :last_post_id, :inserted_at]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          forum_id: pos_integer() | nil,
          user_id: pos_integer() | nil,
          title: String.t(),
          slug: String.t(),
          last_post_id: pos_integer() | nil,
          inserted_at: DateTime.t() | nil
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
