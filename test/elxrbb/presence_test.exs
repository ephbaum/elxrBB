defmodule ElxrBB.PresenceTest do
  use ExUnit.Case, async: false

  alias ElxrBB.{Presence, PubSub}

  setup do
    topic = {:forum, System.unique_integer([:positive])}
    {:ok, topic: topic}
  end

  test "tracking puts the caller on the topic", %{topic: topic} do
    {:ok, _ref} = Presence.track(topic, 1, %{username: "ada"})

    assert Presence.list(topic) == %{1 => [%{username: "ada"}]}
    assert Presence.count(topic) == 1
    assert Presence.present?(topic, 1)
  end

  test "an untracked topic is empty", %{topic: topic} do
    assert Presence.list(topic) == %{}
    assert Presence.count(topic) == 0
    refute Presence.present?(topic, 1)
  end

  test "untrack/1 removes the presence", %{topic: topic} do
    {:ok, ref} = Presence.track(topic, 1, %{})
    :ok = Presence.untrack(ref)

    assert Presence.count(topic) == 0
  end

  test "untracking an unknown ref is harmless", %{topic: topic} do
    assert Presence.untrack(make_ref()) == :ok
    assert Presence.count(topic) == 0
  end

  test "two tabs count as one user until both are gone", %{topic: topic} do
    {:ok, first} = Presence.track(topic, 1, %{tab: :one})
    {:ok, second} = Presence.track(topic, 1, %{tab: :two})

    assert Presence.count(topic) == 1

    Presence.untrack(first)
    assert Presence.present?(topic, 1)

    Presence.untrack(second)
    refute Presence.present?(topic, 1)
  end

  test "a tracked process that dies is cleaned up", %{topic: topic} do
    parent = self()

    pid =
      spawn(fn ->
        Presence.track(topic, 1, %{})
        send(parent, :tracked)
        Process.sleep(:infinity)
      end)

    assert_receive :tracked
    assert Presence.count(topic) == 1

    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}

    # Our monitor and the presence server's fired independently, so wait for
    # the server to have processed its own :DOWN rather than assuming it beat us.
    assert eventually(fn -> Presence.count(topic) == 0 end)
  end

  test "a process holding several presences loses all of them at once", %{topic: topic} do
    other = {:forum, System.unique_integer([:positive])}
    parent = self()

    pid =
      spawn(fn ->
        Presence.track(topic, 1, %{})
        Presence.track(other, 1, %{})
        send(parent, :tracked)
        Process.sleep(:infinity)
      end)

    assert_receive :tracked
    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
    assert eventually(fn -> Presence.count(topic) == 0 end)
    assert eventually(fn -> Presence.count(other) == 0 end)
  end

  test "subscribers receive a join diff", %{topic: topic} do
    PubSub.subscribe(Presence.pubsub_topic(topic))
    {:ok, _ref} = Presence.track(topic, 7, %{username: "grace"})

    assert_receive {:presence_diff, ^topic, %{joins: joins, leaves: leaves}}
    assert joins == %{7 => [%{username: "grace"}]}
    assert leaves == %{}
  end

  test "subscribers receive a leave diff", %{topic: topic} do
    {:ok, ref} = Presence.track(topic, 7, %{})
    PubSub.subscribe(Presence.pubsub_topic(topic))
    Presence.untrack(ref)

    assert_receive {:presence_diff, ^topic, %{joins: %{}, leaves: %{7 => _}}}
  end

  test "diffs for one topic do not leak into another", %{topic: topic} do
    other = {:forum, System.unique_integer([:positive])}
    PubSub.subscribe(Presence.pubsub_topic(other))

    {:ok, _ref} = Presence.track(topic, 1, %{})

    refute_receive {:presence_diff, ^topic, _}, 50
  end

  test "update/2 replaces the meta", %{topic: topic} do
    {:ok, ref} = Presence.track(topic, 1, %{typing?: false})
    :ok = Presence.update(ref, %{typing?: true})

    assert Presence.list(topic) == %{1 => [%{typing?: true}]}
  end

  test "update/2 accepts a function over the current meta", %{topic: topic} do
    {:ok, ref} = Presence.track(topic, 1, %{username: "ada", typing?: false})
    :ok = Presence.update(ref, &Map.put(&1, :typing?, true))

    assert Presence.list(topic) == %{1 => [%{username: "ada", typing?: true}]}
  end

  test "update/2 on an unknown ref reports it", %{topic: topic} do
    assert Presence.update(make_ref(), %{}) == {:error, :not_found}
    assert Presence.count(topic) == 0
  end

  test "tracking another process rather than the caller", %{topic: topic} do
    task = Task.async(fn -> Process.sleep(:timer.seconds(5)) end)
    {:ok, _ref} = Presence.track(task.pid, topic, 1, %{})

    assert Presence.count(topic) == 1

    Task.shutdown(task, :brutal_kill)
    assert eventually(fn -> Presence.count(topic) == 0 end)
  end

  test "many concurrent joins are all recorded", %{topic: topic} do
    parent = self()

    tasks =
      for id <- 1..100 do
        Task.async(fn ->
          {:ok, _ref} = Presence.track(topic, id, %{})
          send(parent, {:joined, id})
          receive do: (:stop -> :ok)
        end)
      end

    for _ <- 1..100, do: assert_receive({:joined, _})
    assert Presence.count(topic) == 100

    Enum.each(tasks, &send(&1.pid, :stop))
    Enum.each(tasks, &Task.await/1)

    assert eventually(fn -> Presence.count(topic) == 0 end)
  end

  defp eventually(fun, attempts \\ 100) do
    cond do
      fun.() -> true
      attempts == 0 -> false
      true -> Process.sleep(10) && eventually(fun, attempts - 1)
    end
  end
end
