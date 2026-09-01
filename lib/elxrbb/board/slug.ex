defmodule ElxrBB.Board.Slug do
  @moduledoc """
  URL slugs for forums and topics.

  phpBB shipped `viewtopic.php?t=1234`. We can do better without inventing a
  dependency: lowercase, strip anything that is not a letter, digit or space,
  collapse runs of whitespace into hyphens, and truncate on a word boundary.
  The id still leads the URL, so a slug collision is cosmetic rather than a bug.
  """

  @max_length 72

  @doc """
  Builds a slug from `string`.

  Returns `"untitled"` when nothing survives normalisation, so a topic titled
  entirely in emoji still gets a usable URL.

      iex> ElxrBB.Board.Slug.slugify("Elixir's  \\"Distributed\\" Glory!")
      "elixirs-distributed-glory"
  """
  @spec slugify(String.t()) :: String.t()
  def slugify(string) when is_binary(string) do
    string
    |> String.normalize(:nfd)
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9\s-]/u, "")
    |> String.trim()
    |> String.replace(~r/[\s-]+/, "-")
    |> String.trim("-")
    |> truncate()
    |> case do
      "" -> "untitled"
      slug -> slug
    end
  end

  defp truncate(slug) when byte_size(slug) <= @max_length, do: slug

  defp truncate(slug) do
    slug
    |> binary_part(0, @max_length)
    |> String.replace(~r/-[^-]*$/, "")
    |> String.trim("-")
  end
end
