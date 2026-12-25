defmodule ElxrBB.Board.ValidationTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.Board

  test "a record is built from string keys, as a form sends them" do
    assert {:ok, %{username: "ada"}} = Board.create_user(%{"username" => " ada "})
  end

  test "every problem is reported, not only the first" do
    assert errors_on(Board.create_user(%{username: "a!"})) == %{
             username: [
               "may only contain letters, digits, _ and -",
               "should be at least 3 character(s)"
             ]
           }
  end

  test "blank text counts as missing" do
    assert errors_on(Board.create_user(%{username: "   "})) == %{username: ["can't be blank"]}
    assert errors_on(Board.create_forum(%{})) == %{name: ["can't be blank"]}
  end

  test "text that PostgreSQL cannot store is an error, not a crash" do
    for name <- [42, <<255, 255, 255>>, "zero \0 byte"] do
      assert %{name: [_message]} = errors_on(Board.create_forum(%{name: name}))
    end
  end

  test "a username cannot smuggle in a second line" do
    assert %{username: [_message]} = errors_on(Board.create_user(%{username: "ada\nadmin"}))
  end

  test "a caller cannot choose their own role or id" do
    assert {:ok, user} = Board.create_user(%{username: "mallory", id: 1_000_000, role: :admin})

    assert user.role == :member
    assert user.id != 1_000_000
  end
end
