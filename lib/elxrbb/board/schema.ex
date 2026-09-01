defmodule ElxrBB.Board.Schema do
  @moduledoc """
  The small validation helpers the board records share.

  This is not an attempt to rebuild Ecto. The core has no dependencies on
  purpose, and the rules a bulletin board actually needs -- required, length,
  format, inclusion -- fit in one module. Validation returns
  `{:error, [field: message]}` so the eventual web layer can render errors
  next to fields without translating anything.
  """

  @type errors :: [{atom(), String.t()}]

  @doc """
  Runs `validators` against `attrs` and builds `struct` from the cast fields.
  """
  @spec build(module(), map(), [atom()], [(map() -> errors())]) ::
          {:ok, struct()} | {:error, errors()}
  def build(module, attrs, fields, validators) do
    attrs = normalize(attrs)

    case Enum.flat_map(validators, & &1.(attrs)) do
      [] -> {:ok, struct(module, Map.take(attrs, fields))}
      errors -> {:error, Enum.uniq_by(errors, &elem(&1, 0))}
    end
  end

  @doc "Requires that every field in `fields` is present and non-blank."
  @spec required(map(), [atom()]) :: errors()
  def required(attrs, fields) do
    for field <- fields, blank?(Map.get(attrs, field)), do: {field, "is required"}
  end

  @doc "Requires the string in `field` to be between `min` and `max` characters."
  @spec length(map(), atom(), pos_integer(), pos_integer()) :: errors()
  def length(attrs, field, min, max) do
    case Map.get(attrs, field) do
      value when is_binary(value) ->
        case String.length(value) do
          n when n < min -> [{field, "must be at least #{min} characters"}]
          n when n > max -> [{field, "must be at most #{max} characters"}]
          _ -> []
        end

      _ ->
        []
    end
  end

  @doc "Requires the string in `field` to match `regex`."
  @spec format(map(), atom(), Regex.t(), String.t()) :: errors()
  def format(attrs, field, regex, message) do
    case Map.get(attrs, field) do
      value when is_binary(value) ->
        if Regex.match?(regex, value), do: [], else: [{field, message}]

      _ ->
        []
    end
  end

  @doc "Requires the value in `field` to be one of `allowed`."
  @spec inclusion(map(), atom(), [term()]) :: errors()
  def inclusion(attrs, field, allowed) do
    case Map.fetch(attrs, field) do
      {:ok, value} ->
        if value in allowed, do: [], else: [{field, "is invalid"}]

      :error ->
        []
    end
  end

  @doc """
  Trims binary values and returns an atom-keyed map.

  A form sends string keys, so those are converted -- but only to atoms that
  already exist, and a key with no matching atom is dropped rather than carried
  along as a binary. That keeps the atom table safe from anything the outside
  world can send, and keeps the result a map with exactly one kind of key.
  """
  @spec normalize(map()) :: map()
  def normalize(attrs) do
    Enum.reduce(attrs, %{}, fn {key, value}, acc ->
      case cast_key(key) do
        {:ok, key} -> Map.put(acc, key, trim(value))
        :error -> acc
      end
    end)
  end

  defp trim(value) when is_binary(value), do: String.trim(value)
  defp trim(value), do: value

  defp blank?(nil), do: true
  defp blank?(""), do: true
  defp blank?(_), do: false

  defp cast_key(key) when is_atom(key), do: {:ok, key}

  defp cast_key(key) when is_binary(key) do
    {:ok, String.to_existing_atom(key)}
  rescue
    # An unknown key is not an error: it is a field this record does not have.
    ArgumentError -> :error
  end
end
