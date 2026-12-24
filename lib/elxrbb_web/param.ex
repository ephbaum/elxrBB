defmodule ElxrBBWeb.Param do
  @moduledoc """
  Turns records into the part of a URL that names them, such as `12-why-processes`.

  Only the number counts. The slug is there for people, so a link still works after
  a title changes.
  """

  alias ElxrBB.Board.{Forum, Topic}

  defimpl Phoenix.Param, for: [Forum, Topic] do
    def to_param(record), do: "#{record.id}-#{record.slug}"
  end

  # The largest id that PostgreSQL can store.
  @max_id 9_223_372_036_854_775_807

  @doc "Reads the id from a URL, or raises an error that visitors see as a 404 page."
  @spec id!(String.t()) :: pos_integer()
  def id!(param) do
    case Integer.parse(param) do
      {id, ""} when id in 1..@max_id -> id
      {id, "-" <> _slug} when id in 1..@max_id -> id
      _ -> raise ElxrBBWeb.NotFoundError
    end
  end
end
