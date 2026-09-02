defmodule ElxrBB.Accounts.ProfileTest do
  use ElxrBB.DataCase, async: true

  import ElxrBB.AccountsFixtures

  alias ElxrBB.Accounts

  describe "register_user/1" do
    test "assigns a generated username when none is given" do
      user = unconfirmed_user_fixture()

      assert user.username =~ ~r/^[A-Za-z]+$/
      assert String.length(user.username) >= 3
    end

    test "honours an explicitly supplied username" do
      {:ok, user} = Accounts.register_user(%{email: unique_user_email(), username: "aardvark_1"})

      assert user.username == "aardvark_1"
    end

    test "rejects a username that is already taken, ignoring case" do
      user = user_fixture()

      assert {:error, changeset} =
               Accounts.register_user(%{
                 email: unique_user_email(),
                 username: String.upcase(user.username)
               })

      assert "has already been taken" in errors_on(changeset).username
    end
  end

  describe "update_user_profile/2" do
    setup do
      %{user: user_fixture()}
    end

    test "updates username and bio", %{user: user} do
      assert {:ok, user} =
               Accounts.update_user_profile(user, %{username: "Gadwall", bio: "Hello there."})

      assert user.username == "Gadwall"
      assert user.bio == "Hello there."
    end

    test "trims surrounding whitespace from the username", %{user: user} do
      assert {:ok, user} = Accounts.update_user_profile(user, %{username: "  Gadwall  "})
      assert user.username == "Gadwall"
    end

    test "keeping your own username is not a conflict", %{user: user} do
      assert {:ok, _user} = Accounts.update_user_profile(user, %{username: user.username})
    end

    test "validates length and format", %{user: user} do
      assert {:error, changeset} = Accounts.update_user_profile(user, %{username: "ab"})
      assert "should be at least 3 character(s)" in errors_on(changeset).username

      assert {:error, changeset} =
               Accounts.update_user_profile(user, %{username: String.duplicate("a", 31)})

      assert "should be at most 30 character(s)" in errors_on(changeset).username

      assert {:error, changeset} = Accounts.update_user_profile(user, %{username: "no spaces"})

      assert "may only contain letters, numbers, underscores and hyphens" in errors_on(changeset).username
    end

    test "validates bio length", %{user: user} do
      assert {:error, changeset} =
               Accounts.update_user_profile(user, %{bio: String.duplicate("x", 501)})

      assert "should be at most 500 character(s)" in errors_on(changeset).bio
    end

    test "rejects another user's username, ignoring case", %{user: user} do
      other = user_fixture()

      assert {:error, changeset} =
               Accounts.update_user_profile(user, %{username: String.downcase(other.username)})

      assert "has already been taken" in errors_on(changeset).username
    end
  end

  describe "get_user_by_username/1" do
    test "is case insensitive" do
      user = user_fixture()

      assert Accounts.get_user_by_username(String.downcase(user.username)).id == user.id
      assert Accounts.get_user_by_username(String.upcase(user.username)).id == user.id
    end

    test "returns nil when there is no such user" do
      refute Accounts.get_user_by_username("NoSuchCreature")
    end
  end

  describe "generate_username/0" do
    test "does not return a name that is already taken" do
      user = user_fixture()

      refute Accounts.generate_username() == user.username
      refute Accounts.username_taken?(Accounts.generate_username())
    end
  end
end
