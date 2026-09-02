defmodule ElxrBB.Accounts.Username do
  @moduledoc """
  Generates the whimsical default usernames elxrBB assigns at registration,
  pairing a gerund verb with an animal — `ChortlingAardvark`, `WanderingZebu`.

  The word lists ship in `priv/data` and are read once at compile time, so
  generating a name costs a couple of `:rand` calls and no I/O.

  Not every pair fits inside `max_length/0` (the list holds both
  `Misunderstanding` and `AmericanStaffordshireTerrier`), so the generator only
  ever draws pairs that satisfy the same length rule the changeset enforces.
  """

  @max_length 30

  @priv_data Path.expand("../../../priv/data", __DIR__)
  @animals_path Path.join(@priv_data, "animals.txt")
  @verbs_path Path.join(@priv_data, "gerund_verbs.txt")

  @external_resource @animals_path
  @external_resource @verbs_path

  # Runs at compile time: strip anything that is not a letter (the animal list
  # has entries like "Adelie Penguin" and "Bactrian Camel"), title-case, dedupe.
  load_words = fn path ->
    path
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.replace(&1, ~r/[^A-Za-z]/, ""))
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn <<first::utf8, rest::binary>> -> String.upcase(<<first::utf8>>) <> rest end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @animals load_words.(@animals_path)
  @verbs load_words.(@verbs_path)

  if @animals == [] or @verbs == [] do
    raise "elxrBB username word lists in #{@priv_data} are empty"
  end

  # Verbs sorted shortest first, so "every verb that fits in N characters" is a
  # prefix of the tuple and picking one is a single index lookup.
  @verbs_by_length @verbs |> Enum.sort_by(&byte_size/1) |> List.to_tuple()
  @shortest_verb @verbs |> Enum.map(&byte_size/1) |> Enum.min()

  # How many verbs are at most N bytes long, for every budget a name can leave.
  @verbs_within Map.new(0..@max_length, fn budget ->
                  {budget, Enum.count(@verbs, &(byte_size(&1) <= budget))}
                end)

  # Animals that leave room for at least the shortest verb.
  @usable_animals @animals
                  |> Enum.filter(&(byte_size(&1) + @shortest_verb <= @max_length))
                  |> List.to_tuple()

  if tuple_size(@usable_animals) == 0 do
    raise "no animal name fits within #{@max_length} characters alongside a verb"
  end

  @combinations Enum.reduce(Tuple.to_list(@usable_animals), 0, fn animal, acc ->
                  acc + Map.fetch!(@verbs_within, @max_length - byte_size(animal))
                end)

  @doc """
  Returns a random `GerundAnimal` username, e.g. `"AbidingAardvark"`.

  The result is always at most `max_length/0` characters. Names are not
  guaranteed unique; `ElxrBB.Accounts.generate_username/0` retries against the
  database.
  """
  @spec generate() :: String.t()
  def generate do
    animal = elem(@usable_animals, :rand.uniform(tuple_size(@usable_animals)) - 1)
    fitting_verbs = Map.fetch!(@verbs_within, @max_length - byte_size(animal))
    verb = elem(@verbs_by_length, :rand.uniform(fitting_verbs) - 1)

    verb <> animal
  end

  @doc "Longest username the generator will produce, and the schema will accept."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "Every animal name in the word list, including ones too long to generate."
  @spec animals() :: [String.t()]
  def animals, do: @animals

  @doc "Every gerund verb in the word list."
  @spec verbs() :: [String.t()]
  def verbs, do: @verbs

  @doc "Number of distinct names `generate/0` can produce."
  @spec combinations() :: pos_integer()
  def combinations, do: @combinations
end
