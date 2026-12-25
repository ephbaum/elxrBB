defmodule ElxrBB.PresenceTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Presence

  # Each test uses its own name as the board, so that they do not see each other.
  setup %{test: board} do
    %{board: board, ref: Presence.watch()}
  end

  test "a user is present for as long as the page is open", %{board: board, ref: ref} do
    page = open_page(board, 1)
    assert Presence.users(board) == [1]

    Process.exit(page, :kill)
    assert_receive {^ref, :leave, {^board, :board, 1}, [^page]}
    assert Presence.users(board) == []
  end

  test "a user with two pages open is listed once, until both close", context do
    %{board: board, ref: ref} = context
    [one, two] = [open_page(board, 1), open_page(board, 1)]
    assert Presence.users(board) == [1]

    Process.exit(one, :kill)
    assert_receive {^ref, :leave, {^board, :board, 1}, [^one]}
    assert Presence.users(board) == [1]

    Process.exit(two, :kill)
    assert_receive {^ref, :leave, {^board, :board, 1}, [^two]}
    assert Presence.users(board) == []
  end

  test "each topic has its own readers", %{board: board} do
    open_page(board, 2, {:topic, 7})
    open_page(board, 1, {:topic, 7})
    open_page(board, 3, {:topic, 8})

    assert Presence.users(board, {:topic, 7}) == [1, 2]
    assert Presence.users(board) == []
  end

  test "guests are counted, not listed", %{board: board} do
    for _ <- 1..3, do: open_page(board, nil)

    assert Presence.guests(board) == 3
    assert Presence.users(board) == []
  end

  test "a process can leave without ending", %{board: board} do
    Presence.enter(board, 1)
    assert Presence.users(board) == [1]
    Presence.leave(board, 1)
    assert Presence.users(board) == []
  end

  # Starts a process that stands in for an open page, and waits until it is present.
  defp open_page(board, user_id, place \\ :board) do
    test = self()

    page =
      spawn(fn ->
        Presence.enter(board, user_id, place)
        send(test, {:entered, self()})
        Process.sleep(:infinity)
      end)

    assert_receive {:entered, ^page}
    on_exit(fn -> Process.exit(page, :kill) end)
    page
  end
end
