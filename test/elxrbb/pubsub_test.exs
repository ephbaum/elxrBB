defmodule ElxrBB.PubSubTest do
  use ExUnit.Case, async: false

  alias ElxrBB.PubSub

  setup do
    topic = {:test, System.unique_integer([:positive])}
    on_exit(fn -> :ok end)
    {:ok, topic: topic}
  end

  test "a subscriber receives broadcasts", %{topic: topic} do
    :ok = PubSub.subscribe(topic)
    :ok = PubSub.broadcast(topic, :hello)

    assert_receive :hello
  end

  test "a process that has not subscribed receives nothing", %{topic: topic} do
    :ok = PubSub.broadcast(topic, :hello)

    refute_receive :hello, 50
  end

  test "unsubscribing stops delivery", %{topic: topic} do
    :ok = PubSub.subscribe(topic)
    :ok = PubSub.unsubscribe(topic)
    :ok = PubSub.broadcast(topic, :hello)

    refute_receive :hello, 50
  end

  test "unsubscribing when not subscribed is a no-op", %{topic: topic} do
    assert PubSub.unsubscribe(topic) == :ok
  end

  test "broadcast_from/3 skips the sender", %{topic: topic} do
    parent = self()

    other =
      spawn_link(fn ->
        PubSub.subscribe(topic)
        send(parent, :ready)

        receive do
          message -> send(parent, {:other_got, message})
        end
      end)

    PubSub.subscribe(topic)
    assert_receive :ready

    PubSub.broadcast_from(self(), topic, :hello)

    assert_receive {:other_got, :hello}
    refute_receive :hello, 50
    Process.exit(other, :kill)
  end

  test "subscribers are dropped when they exit", %{topic: topic} do
    parent = self()

    pid =
      spawn(fn ->
        PubSub.subscribe(topic)
        send(parent, :ready)
        Process.sleep(:infinity)
      end)

    assert_receive :ready
    assert PubSub.subscriber_count(topic) == 1

    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}

    # :pg cleans up asynchronously once it sees the exit.
    assert eventually(fn -> PubSub.subscriber_count(topic) == 0 end)
  end

  test "subscribed?/1 reflects membership", %{topic: topic} do
    refute PubSub.subscribed?(topic)
    PubSub.subscribe(topic)
    assert PubSub.subscribed?(topic)
  end

  test "the same process may subscribe to many topics" do
    a = {:test, :a, System.unique_integer([:positive])}
    b = {:test, :b, System.unique_integer([:positive])}

    PubSub.subscribe(a)
    PubSub.subscribe(b)

    PubSub.broadcast(a, :from_a)
    PubSub.broadcast(b, :from_b)

    assert_receive :from_a
    assert_receive :from_b
  end

  defp eventually(fun, attempts \\ 50) do
    cond do
      fun.() -> true
      attempts == 0 -> false
      true -> Process.sleep(10) && eventually(fun, attempts - 1)
    end
  end
end
