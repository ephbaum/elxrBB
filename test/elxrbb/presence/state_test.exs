defmodule ElxrBB.Presence.StateTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Presence.State

  @a :a@board
  @b :b@board
  @topic {:forum, 1}

  # Refs are opaque and cannot be written as literals, so each test gets its own
  # stable set: `ref(1)` is the same ref throughout one test and a different one
  # in the next.
  defp ref(n) do
    case Process.get({:ref, n}) do
      nil ->
        ref = make_ref()
        Process.put({:ref, n}, ref)
        ref

      ref ->
        ref
    end
  end

  test "an empty state lists nothing" do
    state = State.new()

    assert State.list(state, @topic) == %{}
    assert State.count(state, @topic) == 0
    refute State.present?(state, @topic, 1)
    assert State.topics(state) == []
  end

  test "put/6 records a presence" do
    state = State.put(State.new(), @a, @topic, 1, ref(1), %{username: "ada"})

    assert State.list(state, @topic) == %{1 => [%{username: "ada"}]}
    assert State.count(state, @topic) == 1
    assert State.present?(state, @topic, 1)
  end

  test "the same key may hold several metas, one per connection" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{tab: :one})
      |> State.put(@a, @topic, 1, ref(2), %{tab: :two})

    assert %{1 => metas} = State.list(state, @topic)
    assert length(metas) == 2
    assert State.count(state, @topic) == 1
  end

  test "delete/5 removes one meta and leaves the others" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{tab: :one})
      |> State.put(@a, @topic, 1, ref(2), %{tab: :two})
      |> State.delete(@a, @topic, 1, ref(1))

    assert State.list(state, @topic) == %{1 => [%{tab: :two}]}
  end

  test "removing the last meta removes the key" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{})
      |> State.delete(@a, @topic, 1, ref(1))

    refute State.present?(state, @topic, 1)
    assert State.topics(state) == []
  end

  test "deleting something that was never there changes nothing" do
    state = State.put(State.new(), @a, @topic, 1, ref(1), %{})

    assert State.delete(state, @a, @topic, 2, ref(9)) == state
    assert State.delete(state, @b, @topic, 1, ref(1)) == state
  end

  test "a key present on two nodes appears once, with both metas" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{node: :a})
      |> State.put(@b, @topic, 1, ref(2), %{node: :b})

    assert %{1 => metas} = State.list(state, @topic)
    assert Enum.sort_by(metas, & &1.node) == [%{node: :a}, %{node: :b}]
    assert State.count(state, @topic) == 1
  end

  test "nodes only ever write their own slice" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{})
      |> State.put(@b, @topic, 2, ref(2), %{})

    assert Map.keys(State.slice(state, @a)[@topic]) == [1]
    assert Map.keys(State.slice(state, @b)[@topic]) == [2]
  end

  test "replace_node/3 takes a peer's word for its own slice" do
    state = State.put(State.new(), @a, @topic, 1, ref(1), %{})
    slice = %{@topic => %{7 => %{ref(7) => %{username: "grace"}}}}

    state = State.replace_node(state, @b, slice)

    assert State.list(state, @topic) == %{1 => [%{}], 7 => [%{username: "grace"}]}
  end

  test "replace_node/3 with an empty slice drops the node" do
    state =
      State.new()
      |> State.put(@b, @topic, 1, ref(1), %{})
      |> State.replace_node(@b, %{})

    assert State.slice(state, @b) == %{}
    assert State.list(state, @topic) == %{}
  end

  test "replace_node/3 prunes empty keys rather than storing husks" do
    state = State.replace_node(State.new(), @b, %{@topic => %{1 => %{}}})

    assert State.topics(state) == []
  end

  test "drop_node/2 removes everyone who was connected through that node" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{})
      |> State.put(@b, @topic, 2, ref(2), %{})
      |> State.drop_node(@b)

    assert State.list(state, @topic) == %{1 => [%{}]}
  end

  test "a node leaving does not disturb the surviving nodes' view" do
    state =
      State.new()
      |> State.put(@a, @topic, 1, ref(1), %{})
      |> State.put(@b, @topic, 1, ref(2), %{})

    assert State.count(state, @topic) == 1

    state = State.drop_node(state, @b)

    # The user still has a live connection on @a, so they are still online.
    assert State.present?(state, @topic, 1)
  end

  test "topics/1 reports every topic with someone in it" do
    state =
      State.new()
      |> State.put(@a, {:forum, 1}, 1, ref(1), %{})
      |> State.put(@b, {:topic, 9}, 2, ref(2), %{})

    assert Enum.sort(State.topics(state)) == [{:forum, 1}, {:topic, 9}]
  end

  test "presence on one topic is invisible on another" do
    state = State.put(State.new(), @a, {:forum, 1}, 1, ref(1), %{})

    assert State.list(state, {:forum, 2}) == %{}
  end
end
