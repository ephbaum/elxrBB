# The cluster tests need a named node, which needs epmd. Start it if it is not
# already up; where distribution is unavailable entirely (a locked-down CI
# container, say) those tests are excluded rather than failing for reasons that
# have nothing to do with the code under test.
defmodule TestDistribution do
  @name :"elxrbb_test@127.0.0.1"

  def start do
    case :net_kernel.start([@name, :longnames]) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
      {:error, _reason} -> start_epmd_and_retry()
    end
  end

  defp start_epmd_and_retry do
    case System.cmd("epmd", ["-daemon"], stderr_to_stdout: true) do
      {_output, 0} ->
        case :net_kernel.start([@name, :longnames]) do
          {:ok, _pid} -> :ok
          {:error, {:already_started, _pid}} -> :ok
          {:error, reason} -> {:error, reason}
        end

      {_output, _status} ->
        {:error, :no_epmd}
    end
  rescue
    ErlangError -> {:error, :no_epmd}
  end
end

exclude =
  case TestDistribution.start() do
    :ok ->
      Node.set_cookie(:elxrbb_test_cookie)
      []

    {:error, reason} ->
      IO.puts(
        :stderr,
        "distributed Erlang unavailable (#{inspect(reason)}); skipping cluster tests"
      )

      [:distributed]
  end

ExUnit.start(exclude: exclude)
