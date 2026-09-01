defmodule ElxrBB.CountersTest do
  use ExUnit.Case, async: false

  import ElxrBB.BoardCase, only: [reset_counters: 0]

  alias ElxrBB.Counters

  setup do
    reset_counters()
    :ok
  end

  defp key, do: {:test, System.unique_integer([:positive])}

  test "bump/2 returns the running total" do
    key = key()

    assert Counters.bump(key) == 1
    assert Counters.bump(key) == 2
    assert Counters.bump(key, 10) == 12
    assert Counters.get(key) == 12
  end

  test "an unknown counter reads as zero" do
    assert Counters.get(key()) == 0
  end

  test "counters may go down" do
    key = key()
    Counters.bump(key, 5)

    assert Counters.bump(key, -2) == 3
  end

  test "get/1 includes both the flushed base and the pending delta" do
    key = key()
    Counters.bump(key, 3)
    Counters.flush()

    assert Counters.get(key) == 3

    Counters.bump(key, 4)
    assert Counters.get(key) == 7
    assert Counters.pending() |> Map.get(key) == 4
  end

  test "put_base/2 seeds a value read back from storage" do
    key = key()
    Counters.put_base(key, 1_000)
    Counters.bump(key)

    assert Counters.get(key) == 1_001
    # Seeding is not a change, so it must not be flushed back out.
    assert Counters.flush() == %{key => 1}
  end

  test "flush/0 hands the deltas to the sink exactly once" do
    parent = self()
    key = key()

    on_exit(fn -> Counters.configure(sink: fn _deltas -> :ok end) end)
    Counters.configure(sink: fn deltas -> send(parent, {:flushed, deltas}) end)

    Counters.bump(key, 7)
    Counters.flush()

    assert_receive {:flushed, deltas}
    assert deltas[key] == 7

    # Nothing is pending any more, so a second flush must not call the sink at
    # all -- an empty batch is a wasted round trip to storage.
    Counters.flush()
    refute_receive {:flushed, _}, 50
  end

  test "flushing leaves the total unchanged" do
    key = key()
    Counters.bump(key, 9)

    assert Counters.flush() == %{key => 9}
    assert Counters.get(key) == 9
    assert Counters.pending() == %{}
  end

  test "forget/1 drops the counter entirely" do
    key = key()
    Counters.bump(key, 5)
    Counters.forget(key)

    assert Counters.get(key) == 0
  end

  test "get_many/1 reads a batch in one pass" do
    a = key()
    b = key()
    Counters.bump(a, 2)
    Counters.bump(b, 3)

    assert Counters.get_many([a, b]) == %{a => 2, b => 3}
  end

  test "concurrent bumps do not lose increments" do
    key = key()
    tasks = 50
    per_task = 200

    for _ <- 1..tasks do
      Task.async(fn -> Enum.each(1..per_task, fn _ -> Counters.bump(key) end) end)
    end
    |> Task.await_many(:timer.seconds(30))

    assert Counters.get(key) == tasks * per_task
  end

  test "increments landing during a flush survive into the next window" do
    key = key()
    flushes = 40

    writer =
      Task.async(fn ->
        Enum.each(1..5_000, fn _ -> Counters.bump(key) end)
      end)

    flusher =
      Task.async(fn ->
        Enum.each(1..flushes, fn _ ->
          Counters.flush()
          Process.sleep(1)
        end)
      end)

    Task.await_many([writer, flusher], :timer.seconds(30))
    Counters.flush()

    # Nothing was double-counted and nothing was clobbered by a concurrent
    # flush: the total is exactly what was written.
    assert Counters.get(key) == 5_000
    assert Counters.pending() == %{}
  end
end
