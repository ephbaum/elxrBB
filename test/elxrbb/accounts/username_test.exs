defmodule ElxrBB.Accounts.UsernameTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Accounts.Username

  describe "generate/0" do
    test "pairs a gerund verb with an animal" do
      verbs = MapSet.new(Username.verbs())
      animals = MapSet.new(Username.animals())

      for _ <- 1..200 do
        name = Username.generate()

        assert name =~ ~r/^[A-Za-z]+$/
        assert String.length(name) <= Username.max_length()

        assert Enum.any?(verbs, fn verb ->
                 String.starts_with?(name, verb) and
                   MapSet.member?(animals, String.replace_prefix(name, verb, ""))
               end),
               "#{name} is not a verb/animal pair"
      end
    end

    test "does not always return the same name" do
      names = Enum.map(1..50, fn _ -> Username.generate() end)
      assert length(Enum.uniq(names)) > 1
    end
  end

  describe "word lists" do
    test "are non-empty, deduplicated and letters-only" do
      for list <- [Username.verbs(), Username.animals()] do
        refute list == []
        assert Enum.uniq(list) == list
        assert Enum.all?(list, &(&1 =~ ~r/^[A-Z][A-Za-z]*$/))
      end
    end

    test "multi-word animals are collapsed rather than dropped" do
      assert "AdeliePenguin" in Username.animals()
    end

    test "combinations/0 counts only pairs that fit the length limit" do
      assert Username.combinations() > 100_000
      assert Username.combinations() < length(Username.verbs()) * length(Username.animals())
    end
  end
end
