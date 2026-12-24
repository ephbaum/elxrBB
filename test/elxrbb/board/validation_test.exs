defmodule ElxrBB.Board.ValidationTest do
  use ExUnit.Case, async: true

  doctest ElxrBB.Board.Validation

  alias ElxrBB.Board.{Forum, Post, Topic, User}

  test "a record is built from string keys, as a form sends them" do
    assert {:ok, %User{username: "ada"}} = User.new(%{"username" => " ada "})
  end

  test "every problem is reported, not only the first" do
    assert {:error, errors} = User.new(%{username: "a!"})

    assert errors == [
             username: "must be at least 3 characters",
             username: "may only contain letters, digits, _ and -"
           ]
  end

  test "blank text counts as missing" do
    assert User.new(%{username: "   "}) == {:error, [username: "is required"]}
    assert Forum.new(%{}) == {:error, [name: "is required"]}
    assert Topic.new(%{title: nil}) == {:error, [title: "is required"]}
    assert Post.new(%{body: ""}) == {:error, [body: "is required"]}
  end

  test "a value that is not text is an error, not a crash" do
    assert User.new(%{username: 42}) == {:error, [username: "must be text"]}
    assert Topic.new(%{title: <<255, 255, 255>>}) == {:error, [title: "must be text"]}
  end

  test "a username cannot smuggle in a second line" do
    assert {:error, [username: _]} = User.new(%{username: "ada\nadmin"})
  end

  test "a caller cannot choose their own role or id" do
    assert {:ok, user} = User.new(%{"role" => "admin", username: "mallory", id: 1, role: :admin})

    assert user.role == :member
    assert user.id == nil
  end
end
