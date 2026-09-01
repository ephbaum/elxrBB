defmodule ElxrBB.Board.SlugTest do
  use ExUnit.Case, async: true

  doctest ElxrBB.Board.Slug

  alias ElxrBB.Board.Slug

  test "lowercases and hyphenates" do
    assert Slug.slugify("Hello World") == "hello-world"
  end

  test "collapses runs of whitespace and hyphens" do
    assert Slug.slugify("too   many --- spaces") == "too-many-spaces"
  end

  test "drops punctuation" do
    assert Slug.slugify("What's new in Elixir 1.18?!") == "whats-new-in-elixir-118"
  end

  test "strips leading and trailing whitespace" do
    assert Slug.slugify("  padded  ") == "padded"
  end

  test "falls back for titles with nothing sluggable in them" do
    assert Slug.slugify("🎉🎉🎉") == "untitled"
    assert Slug.slugify("") == "untitled"
  end

  test "truncates long titles on a word boundary" do
    slug = Slug.slugify(String.duplicate("elixir ", 40))

    assert byte_size(slug) <= 72
    refute String.ends_with?(slug, "-")
    assert String.ends_with?(slug, "elixir")
  end

  test "never leaves a trailing hyphen" do
    assert Slug.slugify("trailing --- ") == "trailing"
  end
end
