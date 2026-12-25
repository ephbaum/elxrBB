defmodule ElxrBB.Board.SlugTest do
  use ExUnit.Case, async: true

  doctest ElxrBB.Board.Slug

  alias ElxrBB.Board.Slug

  test "lowercases and hyphenates" do
    assert Slug.slugify("Hello World") == "hello-world"
  end

  test "leaves no hyphens at the ends" do
    assert Slug.slugify("  Hello, World!  ") == "hello-world"
  end

  test "keeps a contraction in one piece" do
    assert Slug.slugify("What's new?") == "whats-new"
  end

  test "cuts a long title between words" do
    slug = Slug.slugify(String.duplicate("elixir ", 40))

    assert byte_size(slug) <= 72
    assert String.ends_with?(slug, "elixir")
  end

  test "cuts one very long word rather than losing it" do
    assert Slug.slugify(String.duplicate("a", 100)) == String.duplicate("a", 72)
  end

  test "falls back when the title is blank" do
    assert Slug.slugify("") == "untitled"
    assert Slug.slugify("   ") == "untitled"
  end
end
