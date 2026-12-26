defmodule ElxrBB.LeavingTest do
  use ElxrBB.DataCase, async: true

  alias ElxrBB.{Accounts, Board, Events, Notifications, Repo}
  alias ElxrBB.Accounts.{Cleanup, Session, SignInEmail}
  alias ElxrBB.Board.Recent

  @email "ada@example.com"

  setup do
    session = join("ada")
    {:ok, bob} = Board.create_user(%{username: "bob"})
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    ada = session.account.user
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
    {:ok, reply} = Board.create_post(topic.id, bob.id, %{body: "Hello, you"})

    %{session: session, ada: ada, bob: bob, forum: forum, topic: topic, reply: reply}
  end

  test "no table holds the address or the name afterwards", context do
    %{session: session, ada: ada, topic: topic, reply: reply} = context
    Accounts.create_link(@email)
    Accounts.request_link(%{"email" => @email})
    Notifications.notify(reply.id)

    # This looks everywhere, so that a table which is added later cannot be forgotten.
    assert Enum.sort(tables_with(@email)) == ["accounts", "links", "oban_jobs"]
    assert "users" in tables_with("ada")

    assert {:ok, [_ended]} = Accounts.delete_account(session)
    assert tables_with(@email) == []
    assert tables_with("ada") == []
    assert Notifications.list(ada.id) == []
    assert [%{body: "First", user: author}, _reply] = Board.list_posts(topic.id)
    assert author.username == "deleted user #{ada.id}"
  end

  test "the text of posts that they deleted is gone too", context do
    %{session: session, ada: ada, topic: topic} = context
    {:ok, regret} = Board.create_post(topic.id, ada.id, %{body: "Regrettable"})
    {:ok, _post} = Board.delete_post(regret.id, ada.id)
    assert "posts" in tables_with("Regrettable")

    {:ok, _ended} = Accounts.delete_account(session)
    assert tables_with("Regrettable") == []
  end

  test "every session ends, and a page that is still open can do nothing", context do
    %{session: session, ada: ada, forum: forum} = context
    {:ok, _token} = Accounts.sign_in_with_link(Accounts.create_link(@email))

    assert {:ok, [_, _]} = Accounts.delete_account(session)
    assert Repo.aggregate(Session, :count) == 0

    assert Board.create_topic(forum.id, ada.id, %{title: "Still here", body: "x"}) ==
             {:error, :not_allowed}

    assert Accounts.delete_account(session) == {:error, :not_allowed}
  end

  test "the address and the name can be used again", %{session: session, ada: ada} do
    {:ok, _ended} = Accounts.delete_account(session)
    assert join("ada").account.user_id != ada.id
  end

  test "nobody can take the name of someone who will leave", %{ada: ada} do
    assert %{username: [_message]} =
             errors_on(Board.create_user(%{username: "deleted user #{ada.id}"}))
  end

  test "it needs a recent sign-in", %{session: session} do
    old = %{session | inserted_at: DateTime.add(DateTime.utc_now(), -20, :minute)}
    assert Accounts.delete_account(old) == {:error, :sign_in_again}
    assert "accounts" in tables_with(@email)
  end

  test "an admin has to hand over first", %{session: session, ada: ada} do
    {:ok, _user} = Board.set_role(:system, ada.id, :admin)
    assert Accounts.delete_account(session) == {:error, :not_allowed}
    assert "accounts" in tables_with(@email)
  end

  test "recent activity forgets them", %{session: session, ada: ada, bob: bob, topic: topic} do
    Events.subscribe(:board, {:user, ada.id})
    Events.subscribe(:board, {:topic, topic.id})
    {:ok, _post} = Board.create_post(topic.id, ada.id, %{body: "Bye"})
    {:ok, _post} = Board.create_post(topic.id, bob.id, %{body: "Bye, you"})
    assert_receive {:event, %{type: :reply_posted, actor: %{username: "ada"}} = by_ada}
    assert_receive {:event, %{type: :reply_posted, actor: %{username: "bob"}} = by_bob}

    {:ok, _ended} = Accounts.delete_account(session)
    assert_receive {:event, %{type: :user_left} = left}
    assert Enum.reduce([by_ada, by_bob, left], [], &Recent.add(&2, &1)) == [by_bob]
  end

  test "finished sign-in jobs lose their address after an hour, whoever asked" do
    Accounts.request_link(%{"email" => "stranger@example.com"})
    Oban.drain_queue(queue: :email)
    assert perform_job(Cleanup, %{}) == :ok
    assert "oban_jobs" in tables_with("stranger@example.com")

    Repo.update_all(Oban.Job, set: [inserted_at: DateTime.add(DateTime.utc_now(), -1, :hour)])
    Accounts.request_link(%{"email" => "waiting@example.com"})
    assert perform_job(Cleanup, %{}) == :ok
    refute "oban_jobs" in tables_with("stranger@example.com")
    assert [%{args: %{"email" => "waiting@example.com"}}] = all_enqueued(worker: SignInEmail)
  end

  defp join(username) do
    link = Accounts.create_link("#{username}@example.com")
    {:ok, _user} = Accounts.register(link, %{"username" => username})
    {:ok, token} = Accounts.sign_in_with_link(link)
    {:ok, session} = Accounts.fetch_session(token)
    session
  end

  # The names of all tables with a row in which `text` is a whole word.
  defp tables_with(text) do
    %{rows: tables} =
      Repo.query!("SELECT tablename FROM pg_tables WHERE schemaname = 'public'")

    for [table] <- tables,
        %{rows: [[true]]} <- [
          Repo.query!(
            ~s|SELECT EXISTS (SELECT 1 FROM "#{table}" t WHERE t::text ~ $1)|,
            ["\\m#{Regex.escape(text)}\\M"]
          )
        ],
        do: table
  end
end
