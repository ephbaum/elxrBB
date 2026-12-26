defmodule ElxrBB.AccountsTest do
  use ElxrBB.DataCase, async: true

  import Swoosh.TestAssertions

  alias ElxrBB.{Accounts, Board, Repo}
  alias ElxrBB.Accounts.{Account, Cleanup, Link, Session, SignInEmail}

  @password "correct horse battery"

  describe "sign-in links" do
    test "the email has a link that works, and the job does not hold it" do
      assert Accounts.request_link(%{"email" => " Ada@Example.com "}) == {:ok, "ada@example.com"}
      assert [%{args: %{"email" => "ada@example.com"} = args}] = all_enqueued()
      assert map_size(args) == 1

      assert %{success: 1} = Oban.drain_queue(queue: :email)

      assert_email_sent(fn email ->
        assert email.to == [{"", "ada@example.com"}]
        [_, token] = Regex.run(~r"/sign-in/(\S+)", email.text_body)
        assert Accounts.check_link(token) == {:new, "ada@example.com"}
      end)
    end

    test "asking again at once does not send a second email" do
      for _ <- 1..3, do: Accounts.request_link(%{"email" => "ada@example.com"})
      Accounts.request_link(%{"email" => "bob@example.com"})
      assert length(all_enqueued(worker: SignInEmail)) == 2
    end

    test "an address that cannot be right is refused" do
      for email <- ["", "ada", "a@b@c", "a b@c", "a@b\nBcc: x@y", "a@b\0", <<255>>, nil] do
        assert %{email: [_ | _]} = errors_on(Accounts.request_link(%{"email" => email}))
      end
    end

    test "the first one makes an account and a user, and later ones find them" do
      link = Accounts.create_link("ada@example.com")
      assert Accounts.sign_in_with_link(link) == :error

      link = Accounts.create_link("ada@example.com")
      assert {:ok, user} = Accounts.register(link, %{"username" => "ada"})
      assert {:ok, token} = Accounts.sign_in_with_link(link)
      assert {:ok, session} = Accounts.fetch_session(token)
      assert session.account.user == user

      link = Accounts.create_link("ada@example.com")
      assert Accounts.check_link(link) == {:member, "ada@example.com"}
    end

    test "a link works once, and not for long" do
      join("ada")
      used = Accounts.create_link("ada@example.com")
      assert {:ok, _token} = Accounts.sign_in_with_link(used)
      assert Accounts.sign_in_with_link(used) == :error

      old = Accounts.create_link("ada@example.com")
      age(Link, 15 * 60)
      assert Accounts.check_link(old) == :error
      assert Accounts.sign_in_with_link(old) == :error
      assert Accounts.register(old, %{"username" => "eve"}) == {:error, :invalid_link}
    end

    test "if the account cannot be made, there is no user and no event either" do
      join("ada")
      ElxrBB.Events.subscribe(:board)
      link = Accounts.create_link("ada@example.com")

      assert %{email: [_message]} = errors_on(Accounts.register(link, %{"username" => "second"}))
      refute Repo.get_by(Board.User, username: "second")
      refute_received {:event, %{record: %{username: "second"}}}
    end
  end

  describe "sessions" do
    test "the database does not hold what the browser holds" do
      token = join("ada")
      refute Repo.get_by(Session, token_hash: token)
      assert {:ok, _session} = Accounts.fetch_session(token)
    end

    test "a session ends when you sign out, or after two weeks" do
      token = join("ada")
      assert %Session{} = Accounts.sign_out(token)
      assert Accounts.fetch_session(token) == :error
      assert Accounts.sign_out(token) == nil

      token = join("bob")
      age(Session, 14 * 24 * 60 * 60)
      assert Accounts.fetch_session(token) == :error
    end

    test "old links and sessions are deleted every day" do
      join("ada")
      Accounts.create_link("ada@example.com")
      age(Link, 15 * 60)
      age(Session, 14 * 24 * 60 * 60)
      join("bob")
      Accounts.create_link("bob@example.com")

      assert perform_job(Cleanup, %{}) == :ok
      assert {Repo.aggregate(Link, :count), Repo.aggregate(Session, :count)} == {1, 1}
    end
  end

  describe "passwords" do
    test "a password signs its owner in, and nobody else" do
      {:ok, session} = Accounts.fetch_session(join("ada"))
      assert Accounts.sign_in_with_password("ada@example.com", @password) == :error

      assert {:ok, []} = Accounts.set_password(session, %{"password" => @password})
      assert {:ok, _token} = Accounts.sign_in_with_password("ADA@example.com", @password)
      assert Accounts.sign_in_with_password("ada@example.com", "wrong") == :error
      assert Accounts.sign_in_with_password("bob@example.com", @password) == :error
      assert Accounts.sign_in_with_password("\0", @password) == :error
    end

    test "only its hash is stored" do
      {:ok, session} = Accounts.fetch_session(join("ada"))
      {:ok, []} = Accounts.set_password(session, %{"password" => @password})

      account = Repo.get_by!(Account, email: "ada@example.com")
      assert account.password_hash =~ "$pbkdf2-sha512$"
      refute inspect(account) =~ "pbkdf2"
    end

    test "it needs 12 characters" do
      {:ok, session} = Accounts.fetch_session(join("ada"))

      assert errors_on(Accounts.set_password(session, %{"password" => "short"})) ==
               %{password: ["should be at least 12 character(s)"]}
    end

    test "a new password ends the other sessions" do
      here = join("ada")
      {:ok, there} = Accounts.sign_in_with_link(Accounts.create_link("ada@example.com"))
      {:ok, session} = Accounts.fetch_session(here)

      assert {:ok, [_ended]} = Accounts.set_password(session, %{"password" => @password})
      assert {:ok, _session} = Accounts.fetch_session(here)
      assert Accounts.fetch_session(there) == :error
    end

    test "a new password cancels the links that were sent before" do
      {:ok, session} = Accounts.fetch_session(join("ada"))
      join("bob")
      [ada, bob] = for name <- ~w(ada bob), do: Accounts.create_link("#{name}@example.com")

      {:ok, _ended} = Accounts.set_password(session, %{"password" => @password})
      assert Accounts.sign_in_with_link(ada) == :error
      assert {:ok, _token} = Accounts.sign_in_with_link(bob)
    end

    test "it can only be set shortly after signing in" do
      token = join("ada")
      age(Session, 20 * 60)
      {:ok, session} = Accounts.fetch_session(token)

      assert Accounts.set_password(session, %{"password" => @password}) ==
               {:error, :sign_in_again}
    end
  end

  # Makes an account, signs in and returns the session's token.
  defp join(username) do
    link = Accounts.create_link("#{username}@example.com")
    {:ok, _user} = Accounts.register(link, %{"username" => username})
    {:ok, token} = Accounts.sign_in_with_link(link)
    token
  end

  # Moves everything in a table back in time.
  defp age(schema, seconds) do
    Repo.update_all(schema, set: [inserted_at: DateTime.add(DateTime.utc_now(), -seconds)])
  end
end
