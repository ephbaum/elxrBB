defmodule ElxrBB.ClusterTest do
  @moduledoc """
  The claims this project makes about running on more than one machine, checked
  against actual machines.

  Each test starts real peer nodes with `:peer`, boots elxrBB on them, connects
  them, and then asserts on behaviour that only exists across a cluster: a
  broadcast on one node waking a subscriber on another, presence merging into a
  single view, and a node dying taking exactly its own users offline and nobody
  else's.

  These are the tests that would have caught the first attempt's central
  mistake, which was calling the application distributed without ever running
  two of it.
  """

  use ExUnit.Case, async: false

  alias ElxrBB.ClusterHelper, as: Helper

  @moduletag :distributed
  @moduletag timeout: :timer.seconds(120)

  setup do
    [a, b] = peers = start_peers(2)
    on_exit(fn -> Enum.each(peers, &stop_peer/1) end)
    {:ok, a: a, b: b}
  end

  test "the peers see each other", %{a: a, b: b} do
    assert node_name(b) in :erpc.call(node_name(a), Node, :list, [])
  end

  test "a broadcast on one node reaches a subscriber on another", %{a: a, b: b} do
    topic = {:topic, 1}

    # A process on node B subscribes and forwards whatever it receives back to
    # the test process, which lives on neither node.
    :erpc.call(node_name(b), Helper, :relay, [topic, self()])
    assert_receive {:subscribed, ^topic}, 5_000

    :erpc.call(node_name(a), ElxrBB.PubSub, :broadcast, [topic, {:post_created, :hello}])

    assert_receive {:relayed, {:post_created, :hello}}, 5_000
  end

  test "a reply written on one node is announced on the other", %{a: a, b: b} do
    {_forum_id, topic_id} = :erpc.call(node_name(a), Helper, :seed_topic, [])
    pubsub_topic = ElxrBB.Board.topic_topic(topic_id)

    :erpc.call(node_name(b), Helper, :relay, [pubsub_topic, self()])
    assert_receive {:subscribed, ^pubsub_topic}, 5_000

    :erpc.call(node_name(a), Helper, :reply, [topic_id, "from the other node"])

    assert_receive {:relayed, {:post_created, %{body: "from the other node"}}}, 5_000
  end

  test "presence from both nodes merges into one view", %{a: a, b: b} do
    topic = {:forum, 1}

    track(a, topic, 1, %{username: "ada"})
    track(b, topic, 2, %{username: "grace"})

    assert eventually(fn -> presence_count(a, topic) == 2 end)
    assert eventually(fn -> presence_count(b, topic) == 2 end)

    from_a = :erpc.call(node_name(a), ElxrBB.Presence, :list, [topic])
    assert from_a |> Map.keys() |> Enum.sort() == [1, 2]
  end

  test "the same user on both nodes is one person online", %{a: a, b: b} do
    topic = {:forum, 1}

    track(a, topic, 7, %{tab: :laptop})
    track(b, topic, 7, %{tab: :phone})

    assert eventually(fn -> presence_count(a, topic) == 1 end)

    assert %{7 => metas} = :erpc.call(node_name(a), ElxrBB.Presence, :list, [topic])
    assert length(metas) == 2
  end

  test "a node going down takes its users offline and leaves the rest", %{a: a, b: b} do
    topic = {:forum, 1}

    track(a, topic, 1, %{})
    track(b, topic, 2, %{})

    assert eventually(fn -> presence_count(a, topic) == 2 end)

    stop_peer(b)

    assert eventually(fn -> presence_count(a, topic) == 1 end)
    assert Map.keys(:erpc.call(node_name(a), ElxrBB.Presence, :list, [topic])) == [1]
  end

  test "a node joining late is told who is already online", %{a: a} do
    topic = {:forum, 1}

    track(a, topic, 1, %{username: "ada"})

    c = start_peer("late")
    on_exit(fn -> stop_peer(c) end)
    :erpc.call(node_name(c), Node, :connect, [node_name(a)])

    assert eventually(fn -> presence_count(c, topic) == 1 end)
    assert Map.keys(:erpc.call(node_name(c), ElxrBB.Presence, :list, [topic])) == [1]

    # And the newcomer's own users become visible from the original node.
    track(c, topic, 2, %{})
    assert eventually(fn -> presence_count(a, topic) == 2 end)
  end

  # ---------------------------------------------------------------- helpers --

  defp start_peers(count) do
    peers = for n <- 1..count, do: start_peer("n#{n}")

    for {_pid, node} <- peers, {_other_pid, other} <- peers, node != other do
      :erpc.call(node, Node, :connect, [other])
    end

    peers
  end

  defp start_peer(name) do
    {:ok, pid, node} =
      :peer.start_link(%{
        name: :"elxrbb_#{name}_#{System.unique_integer([:positive])}",
        host: ~c"127.0.0.1",
        longnames: true,
        args: [~c"-setcookie", Atom.to_charlist(Node.get_cookie())]
      })

    # The peer boots an empty VM: give it this project's code, then start the
    # application so it has the same supervision tree production would.
    :erpc.call(node, :code, :add_pathsz, [:code.get_path()])
    {:ok, _started} = :erpc.call(node, Application, :ensure_all_started, [:elxrbb])

    {pid, node}
  end

  defp stop_peer({pid, _node}) do
    :peer.stop(pid)
  catch
    :exit, _reason -> :ok
  end

  defp node_name({_pid, node}), do: node

  # Tracks a presence held by a process that stays alive on the peer, the way a
  # LiveView holding a browser connection would.
  defp track(peer, topic, key, meta) do
    parent = self()

    :erpc.call(node_name(peer), Helper, :hold_presence, [topic, key, meta, parent])

    assert_receive {:tracked, ^key}, 5_000
  end

  defp presence_count(peer, topic) do
    :erpc.call(node_name(peer), ElxrBB.Presence, :count, [topic])
  catch
    :error, _reason -> :node_down
    :exit, _reason -> :node_down
  end

  defp eventually(fun, attempts \\ 100) do
    cond do
      fun.() -> true
      attempts == 0 -> false
      true -> Process.sleep(50) && eventually(fun, attempts - 1)
    end
  end
end
