defmodule ElxrBB do
  @moduledoc """
  elxrBB -- a bulletin board built on OTP.

  The public surface is small on purpose:

    * `ElxrBB.Board` -- users, forums, topics, posts, and the events they emit
    * `ElxrBB.Presence` -- who is reading what, right now, across the cluster
    * `ElxrBB.PubSub` -- cluster-wide subscribe/broadcast, built on `:pg`
    * `ElxrBB.Counters` -- the write-hot numbers, kept out of the database

  Nothing in this application knows about HTTP. The web layer subscribes to the
  same events any other consumer would, which is what lets a board render in
  LiveView, expose an API, and feed a bot without three copies of the rules.

  See `ARCHITECTURE.md` for how the pieces fit and why.
  """

  @doc "Returns the running version of the board, or `nil` if it is not loaded."
  @spec version() :: String.t() | nil
  def version do
    case Application.spec(:elxrbb, :vsn) do
      nil -> nil
      vsn -> List.to_string(vsn)
    end
  end
end
