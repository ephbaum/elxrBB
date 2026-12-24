defmodule ElxrBB.Board.Validation do
  @moduledoc """
  The checks that the board's records share.

  Each check returns a list of `{field, message}` pairs, and an empty list means
  the value passed. Lists join with `++`, so a record collects every problem at
  once instead of stopping at the first.
  """

  @type errors :: [{atom(), String.t()}]

  @doc """
  Keeps only `fields` from `attrs`, trimming any text.

  Keys may be atoms or strings, because a web form sends strings. Anything not
  listed in `fields` is dropped.

      iex> ElxrBB.Board.Validation.take(%{"name" => " Elixir ", "id" => 7}, [:name])
      %{name: "Elixir"}
  """
  @spec take(map(), [atom()]) :: map()
  def take(attrs, fields) do
    for field <- fields, {:ok, value} <- [fetch(attrs, field)], into: %{} do
      {field, trim(value)}
    end
  end

  @doc "Checks that `field` has a value."
  @spec required(map(), atom()) :: errors()
  def required(attrs, field) do
    if blank?(attrs[field]), do: [{field, "is required"}], else: []
  end

  @doc "Checks that `field` is text whose length falls in `range`. Skips blanks."
  @spec length(map(), atom(), Range.t()) :: errors()
  def length(attrs, field, min..max//1) do
    value = attrs[field]

    cond do
      blank?(value) -> []
      not text?(value) -> [{field, "must be text"}]
      String.length(value) < min -> [{field, "must be at least #{min} characters"}]
      String.length(value) > max -> [{field, "must be at most #{max} characters"}]
      true -> []
    end
  end

  @doc "Checks that text in `field` matches `regex`. Skips blanks."
  @spec format(map(), atom(), Regex.t(), String.t()) :: errors()
  def format(attrs, field, regex, message) do
    value = attrs[field]

    if is_binary(value) and value != "" and not Regex.match?(regex, value) do
      [{field, message}]
    else
      []
    end
  end

  @doc "Turns a list of errors into a result: `attrs` if the list is empty."
  @spec check(errors(), map()) :: {:ok, map()} | {:error, errors()}
  def check([], attrs), do: {:ok, attrs}
  def check(errors, _attrs), do: {:error, errors}

  defp fetch(attrs, field) do
    with :error <- Map.fetch(attrs, field) do
      Map.fetch(attrs, Atom.to_string(field))
    end
  end

  defp trim(value) when is_binary(value), do: String.trim(value)
  defp trim(value), do: value

  defp blank?(value), do: value in [nil, ""]

  defp text?(value), do: is_binary(value) and String.valid?(value)
end
