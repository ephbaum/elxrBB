defmodule ElxrBB.Board.Slug do
  @moduledoc """
  Turns titles into the readable part of a URL.

  A slug is decoration. The URL also carries the record's id, so two topics may
  share a slug without either becoming unreachable.
  """

  @max_length 72

  @doc """
  Builds a slug from `title`.

      iex> ElxrBB.Board.Slug.slugify("What's new in Elixir?")
      "whats-new-in-elixir"

  Accents are dropped rather than turned into gaps:

      iex> ElxrBB.Board.Slug.slugify("Café résumé")
      "cafe-resume"

  A title with nothing usable in it still gets a slug:

      iex> ElxrBB.Board.Slug.slugify("🎉🎉🎉")
      "untitled"
  """
  @spec slugify(String.t()) :: String.t()
  def slugify(title) when is_binary(title) do
    title
    |> String.normalize(:nfd)
    |> String.replace(~r/[\p{Mn}'’]/u, "")
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
    |> truncate()
    |> or_untitled()
  end

  defp truncate(slug) when byte_size(slug) <= @max_length, do: slug

  defp truncate(slug) do
    slug
    |> binary_part(0, @max_length)
    |> String.replace(~r/-[^-]*$/, "")
  end

  defp or_untitled(""), do: "untitled"
  defp or_untitled(slug), do: slug
end
