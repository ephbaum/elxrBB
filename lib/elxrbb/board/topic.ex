defmodule ElxrBB.Board.Topic do
  @moduledoc """
  A thread of posts inside a forum.

  `:last_post_at` is denormalised onto the topic because it is what forum
  listings sort by, and recomputing it from posts on every index render is the
  other classic bulletin-board performance mistake. It is maintained by
  `ElxrBB.Board` whenever a post is created.
  """

  alias ElxrBB.Board.{Schema, Slug}

  @enforce_keys [:forum_id, :user_id, :title]
  defstruct [
    :id,
    :forum_id,
    :user_id,
    :title,
    :slug,
    :inserted_at,
    :last_post_at,
    :last_post_id,
    pinned?: false,
    locked?: false
  ]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          forum_id: pos_integer(),
          user_id: pos_integer(),
          title: String.t(),
          slug: String.t() | nil,
          pinned?: boolean(),
          locked?: boolean(),
          inserted_at: DateTime.t() | nil,
          last_post_at: DateTime.t() | nil,
          last_post_id: pos_integer() | nil
        }

  @doc "Validates `attrs` and returns a topic, deriving the slug from the title."
  @spec new(map()) :: {:ok, t()} | {:error, Schema.errors()}
  def new(attrs) do
    attrs = attrs |> Schema.normalize() |> put_slug()

    Schema.build(
      __MODULE__,
      attrs,
      [
        :id,
        :forum_id,
        :user_id,
        :title,
        :slug,
        :pinned?,
        :locked?,
        :inserted_at,
        :last_post_at,
        :last_post_id
      ],
      [
        &Schema.required(&1, [:forum_id, :user_id, :title]),
        &Schema.length(&1, :title, 3, 200)
      ]
    )
  end

  defp put_slug(%{slug: slug} = attrs) when is_binary(slug) and slug != "", do: attrs

  defp put_slug(%{title: title} = attrs) when is_binary(title),
    do: Map.put(attrs, :slug, Slug.slugify(title))

  defp put_slug(attrs), do: attrs
end
