defmodule ElxrBB.Board.Validation do
  @moduledoc """
  The checks that the board's records share.
  """

  import Ecto.Changeset

  alias ElxrBB.Board.Slug

  @doc """
  Trims the text in `fields`, and checks that PostgreSQL can store it.

  A browser can send bytes that are not valid text, and the character with the
  number zero, which PostgreSQL does not accept.
  """
  @spec clean_text(Ecto.Changeset.t(), [atom()]) :: Ecto.Changeset.t()
  def clean_text(changeset, fields) do
    Enum.reduce(fields, changeset, fn field, changeset ->
      changeset
      |> validate_change(field, fn _field, value ->
        if String.valid?(value) and not String.contains?(value, <<0>>),
          do: [],
          else: [{field, "must be text"}]
      end)
      |> update_change(field, &trim/1)
    end)
  end

  @doc "Sets `:slug` from the text in `field`, if everything is valid so far."
  @spec put_slug(Ecto.Changeset.t(), atom()) :: Ecto.Changeset.t()
  def put_slug(%{valid?: true} = changeset, field) do
    put_change(changeset, :slug, changeset |> get_field(field) |> Slug.slugify())
  end

  def put_slug(changeset, _field), do: changeset

  defp trim(nil), do: nil
  defp trim(value), do: String.trim(value)
end
