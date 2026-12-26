defmodule ElxrBB.NotificationsTest do
  use ElxrBB.DataCase, async: true

  import Swoosh.TestAssertions

  alias ElxrBB.{Accounts, Board, Notifications}
  alias ElxrBB.Notifications.{EmailWorker, ReplyWorker}

  setup do
    ada = join("ada")
    bob = join("bob")
    eve = join("eve")
    {:ok, forum} = Board.create_forum(%{name: "Elixir"})
    {:ok, topic} = Board.create_topic(forum.id, ada.id, %{title: "Hello", body: "First"})
    [post] = Board.list_posts(topic.id)

    %{ada: ada, bob: bob, eve: eve, topic: topic, post: post}
  end

  describe "who is notified" do
    test "the author of the topic, once the job has run", context do
      %{ada: ada, bob: bob, topic: topic} = context
      reply = reply(topic, bob, "Hi")
      assert Notifications.list(ada.id) == []

      run_jobs()
      assert [%{post_id: post_id, read_at: nil}] = Notifications.list(ada.id)
      assert post_id == reply.id
      assert Notifications.count_unread(bob.id) == 0
    end

    test "the author of the post that was answered, and of the topic", context do
      %{ada: ada, bob: bob, eve: eve, topic: topic} = context
      reply = reply(topic, bob, "Hi")
      reply(topic, eve, "Hi bob", reply)
      run_jobs()

      assert {unread(ada), unread(bob), unread(eve)} == {2, 1, 0}
    end

    test "one person once, and nobody about themselves", context do
      %{ada: ada, bob: bob, topic: topic, post: post} = context
      reply(topic, bob, "Hi", post)
      reply(topic, ada, "I answer myself", post)
      run_jobs()

      assert unread(ada) == 1
    end

    test "nobody, if the post was deleted before the job ran", context do
      %{ada: ada, bob: bob, topic: topic} = context
      reply = reply(topic, bob, "Oops")
      {:ok, _post} = Board.delete_post(reply.id, bob.id)
      run_jobs()

      assert unread(ada) == 0
    end
  end

  test "a job that runs twice notifies once", %{ada: ada, bob: bob, topic: topic} do
    reply = reply(topic, bob, "Hi")
    Notifications.subscribe(ada.id)
    args = %{type: "reply_posted", record_id: reply.id}

    assert perform_job(ReplyWorker, args) == :ok
    assert_received :notifications_changed
    assert perform_job(ReplyWorker, args) == :ok
    refute_received :notifications_changed

    assert unread(ada) == 1
    assert [_only_one] = all_enqueued(worker: EmailWorker)
  end

  test "notifications can be read by topic, or all at once", context do
    %{ada: ada, bob: bob, topic: topic} = context
    {:ok, other} = Board.create_topic(topic.forum_id, ada.id, %{title: "Other", body: "x"})
    reply(topic, bob, "One")
    reply(other, bob, "Two")
    run_jobs()

    Notifications.mark_read(ada.id, topic_id: topic.id)
    assert unread(ada) == 1
    Notifications.mark_read(ada.id)
    assert unread(ada) == 0
    assert length(Notifications.list(ada.id)) == 2
  end

  test "a notification disappears with its post", %{ada: ada, bob: bob, topic: topic} do
    reply = reply(topic, bob, "Hi")
    run_jobs()
    {:ok, _post} = Board.delete_post(reply.id, bob.id)

    assert Notifications.list(ada.id) == []
    assert unread(ada) == 0
  end

  describe "email" do
    test "several replies are one email, after ten minutes", context do
      %{ada: ada, bob: bob, topic: topic} = context
      reply = reply(topic, bob, "One")
      reply(topic, bob, "Two")
      run_jobs()

      assert [job] = all_enqueued(worker: EmailWorker)
      assert_in_delta DateTime.diff(job.scheduled_at, DateTime.utc_now()), 600, 5

      send_emails()

      assert_email_sent(fn email ->
        assert email.to == [{"", "ada@example.com"}]
        assert email.subject == "2 replies to you"
        assert email.text_body =~ "/topics/#{topic.id}-hello?from=#{reply.id}#post-#{reply.id}"
      end)

      # The next one is only about what is new.
      reply(topic, bob, "Three")
      run_jobs()
      send_emails()
      assert_email_sent(subject: "bob replied to you")
      assert unread(ada) == 3
    end

    test "nobody gets an email about what they have read", context do
      %{ada: ada, bob: bob, topic: topic} = context
      reply(topic, bob, "Hi")
      run_jobs()
      Notifications.mark_read(ada.id)
      send_emails()

      assert_no_email_sent()
    end

    test "a member can turn it off", %{ada: ada, bob: bob, topic: topic} do
      account = ElxrBB.Repo.get_by!(Accounts.Account, user_id: ada.id)
      {:ok, _account} = Accounts.set_preferences(account, %{"email_replies" => "false"})
      reply(topic, bob, "Hi")
      run_jobs()
      send_emails()

      assert_no_email_sent()
      assert unread(ada) == 1
    end
  end

  defp join(username) do
    link = Accounts.create_link("#{username}@example.com")
    {:ok, user} = Accounts.register(link, %{username: username})
    user
  end

  defp reply(topic, user, body, parent \\ nil) do
    attrs = %{body: body, parent_id: parent && parent.id}
    {:ok, post} = Board.create_post(topic.id, user.id, attrs)
    post
  end

  defp run_jobs, do: %{failure: 0} = Oban.drain_queue(queue: :notifications)

  # with_scheduled runs the jobs now, without waiting ten minutes.
  defp send_emails, do: %{failure: 0} = Oban.drain_queue(queue: :email, with_scheduled: true)

  defp unread(user), do: Notifications.count_unread(user.id)
end
