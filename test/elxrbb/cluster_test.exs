defmodule ElxrBB.ClusterTest do
  use ExUnit.Case

  alias ElxrBB.Board.{Event, Server}
  alias ElxrBB.Events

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

  defp wait_until(check, tries \\ 100) do
    cond do
      check.() -> :ok
      tries == 0 -> flunk("gave up waiting")
      true -> Process.sleep(20) && wait_until(check, tries - 1)
    end
  end
end
