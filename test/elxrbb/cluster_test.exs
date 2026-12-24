defmodule ElxrBB.ClusterTest do
  use ExUnit.Case

  alias ElxrBB.Board.{Event, Server}
  alias ElxrBB.{Events, Presence}

  @moduletag :cluster

  # Starts a second BEAM with the application running, and connects the two.
  setup do
    erts = "erts-#{:erlang.system_info(:version)}"
    {_output, 0} = System.cmd(Path.join([:code.root_dir(), erts, "bin", "epmd"]), ["-daemon"])
    {:ok, _pid} = Node.start(:"first@127.0.0.1")
    on_exit(&Node.stop/0)

    cookie = Atom.to_charlist(Node.get_cookie())

    {:ok, peer, node} =
      :peer.start_link(%{name: :second, host: ~c"127.0.0.1", args: [~c"-setcookie", cookie]})

    :ok = :erpc.call(node, :code, :add_paths, [:code.get_path()])
    config = for app <- [:phoenix, :elxrbb], do: {app, Application.get_all_env(app)}
    :ok = :erpc.call(node, Application, :put_all_env, [config])
    {:ok, _apps} = :erpc.call(node, Application, :ensure_all_started, [:elxrbb])

    %{peer: peer, node: node}
  end

  test "events cross to another node, but the board does not", %{node: node} do
    Events.subscribe(:board)
    wait_until(fn -> self() in :erpc.call(node, :pg, :get_members, [Events, {:board, :all}]) end)

    {:ok, forum} = :erpc.call(node, Server, :create_forum, [:board, %{name: "Far away"}])

    assert_receive {:event, %Event{type: :forum_created, record: ^forum}}, 1_000
    assert Server.fetch_forum(:board, forum.id) == {:error, {:not_found, :forum}}
  end

  test "people on a node that goes away are no longer online", %{peer: peer, node: node} do
    ref = Presence.watch()

    # An agent is a process that holds a value and runs functions on it. This one
    # holds :board, so it calls Presence.enter(:board, 42) on the other node.
    {:ok, page} = :erpc.call(node, Agent, :start, [Function, :identity, [:board]])
    :ok = :erpc.call(node, Agent, :get, [page, Presence, :enter, [42]])

    assert_receive {^ref, :join, {:board, :board, 42}, [^page]}, 1_000
    assert Presence.users(:board) == [42]

    :peer.stop(peer)
    assert_receive {^ref, :leave, {:board, :board, 42}, [^page]}, 1_000
    assert Presence.users(:board) == []
  end

  defp wait_until(check, tries \\ 100) do
    cond do
      check.() -> :ok
      tries == 0 -> flunk("gave up waiting")
      true -> Process.sleep(20) && wait_until(check, tries - 1)
    end
  end
end
