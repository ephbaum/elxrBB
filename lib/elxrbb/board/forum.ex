defmodule ElxrBB.Board.Forum do
  @moduledoc """
  A forum: the top-level container topics are posted into.

  phpBB nests categories and forums arbitrarily. One level covers what almost
  every board actually uses, and `:parent_id` is here so the second level can
  be added without a migration to the record shape.
  """

  alias ElxrBB.Board.{Schema, Slug}

  @enforce_keys [:name]
  defstruct [
    :id,
    :name,
    :slug,
    :description,
    :parent_id,
    :inserted_at,
    position: 0,
    locked?: false
  ]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          name: String.t(),
          slug: String.t() | nil,
          description: String.t() | nil,
          parent_id: pos_integer() | nil,
          position: integer(),
          locked?: boolean(),
          inserted_at: DateTime.t() | nil
        }

  @doc "Validates `attrs` and returns a forum, deriving the slug from the name."
  @spec new(map()) :: {:ok, t()} | {:error, Schema.errors()}
  def new(attrs) do
    attrs = attrs |> Schema.normalize() |> put_slug()

    Schema.build(
      __MODULE__,
      attrs,
      [:id, :name, :slug, :description, :parent_id, :position, :locked?, :inserted_at],
      [
        &Schema.required(&1, [:name]),
        &Schema.length(&1, :name, 1, 120),
        &Schema.length(&1, :description, 0, 1_000)
      ]
    )
  end

  defp put_slug(%{slug: slug} = attrs) when is_binary(slug) and slug != "", do: attrs

  defp put_slug(%{name: name} = attrs) when is_binary(name),
    do: Map.put(attrs, :slug, Slug.slugify(name))

  defp put_slug(attrs), do: attrs
end
