defmodule ElxrBB.RateLimitTest do
  use ExUnit.Case, async: true

  alias ElxrBB.RateLimit

  # A time long ago, so that no other test counts in the same windows.
  @noon 43_200

  test "allows so many in each window, for each key" do
    [a, b] = [make_ref(), make_ref()]

    assert for(_ <- 1..4, do: RateLimit.hit(a, 3, 60, @noon + 59)) == [:ok, :ok, :ok, :error]
    assert RateLimit.hit(b, 3, 60, @noon + 59) == :ok
    assert RateLimit.hit(a, 3, 60, @noon + 60) == :ok
  end

  test "counts right when many ask at once" do
    key = make_ref()

    results =
      1..200
      |> Task.async_stream(fn _ -> RateLimit.hit(key, 50, 3600) end, max_concurrency: 50)
      |> Enum.map(fn {:ok, result} -> result end)

    # A new hour may begin in the middle, but that is the only way to get more.
    assert Enum.count(results, &(&1 == :ok)) in [50, 100]
  end

  test "forgets old windows" do
    RateLimit.hit(make_ref(), 1, 60, 60)
    assert RateLimit.cleanup(120) > 0
    assert RateLimit.cleanup(120) == 0
  end
end
