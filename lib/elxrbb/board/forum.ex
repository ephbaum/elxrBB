defmodule ElxrBB.Board.Forum do
  @moduledoc """
  A named place for topics.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import ElxrBB.Board.Validation

  @type t :: %__MODULE__{}

  schema "forums" do
    field :name, :string
    field :slug, :string
    field :description, :string
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc "Checks `attrs` for a new forum, and derives the slug from the name."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(forum, attrs) do
    forum
    |> cast(attrs, [:name, :description])
    |> clean_text([:name, :description])
    |> validate_required([:name])
    |> validate_length(:name, max: 120)
    |> validate_length(:description, max: 1_000)
    |> put_slug(:name)
    |> unique_constraint(:name, name: :forums_slug_index)
  end
end
