defmodule ElxrBB.Board.Forum do
  @moduledoc """
  A named place for topics.
  """

  alias ElxrBB.Board.{Slug, Validation}

  @enforce_keys [:name, :slug]
  defstruct [:id, :name, :slug, :description, :inserted_at]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          name: String.t(),
          slug: String.t(),
          description: String.t() | nil,
          inserted_at: DateTime.t() | nil
        }

  @doc "Validates `attrs` and builds a forum, deriving the slug from the name."
  @spec new(map()) :: {:ok, t()} | {:error, Validation.errors()}
  def new(attrs) do
    attrs = Validation.take(attrs, [:name, :description])

    errors =
      Validation.required(attrs, :name) ++
        Validation.length(attrs, :name, 1..120) ++
        Validation.length(attrs, :description, 1..1_000)

    with {:ok, attrs} <- Validation.check(errors, attrs) do
      {:ok, struct!(__MODULE__, Map.put(attrs, :slug, Slug.slugify(attrs.name)))}
    end
  end
end
