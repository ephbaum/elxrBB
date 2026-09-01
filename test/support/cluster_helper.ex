defmodule ElxrBB.ClusterHelper do
  @moduledoc """
  Functions `ElxrBB.ClusterTest` runs *on the peer nodes*.

  A peer boots an empty VM and loads code from the same `_build` directory as
  the test node, so anything it runs has to live in a compiled module. Test
  modules are compiled in memory and never written to disk, which is why these
  helpers are here rather than inline in the test as closures: a closure
  defined in `ElxrBB.ClusterTest` would arrive on the peer with nothing to
  execute it.
  """

  alias ElxrBB.{Board, Presence, PubSub}

  @doc """
  Subscribes a long-lived process on this node to `topic` and forwards every
  message it receives to `dest`.

  Sends `{:subscribed, topic}` to `dest` once it is listening, so the caller
  never has to guess when the subscription took effect.
  """
  @spec relay(term(), pid()) :: pid()
  def relay(topic, dest) do
    spawn(fn ->
      PubSub.subscribe(topic)
      send(dest, {:subscribed, topic})
      forward(dest)
    end)
  end

  @doc """
  Tracks `key` on `topic` from a process that stays alive, the way a LiveView
  holding a browser connection does, and reports `{:tracked, key}` to `dest`.
  """
  @spec hold_presence(term(), term(), map(), pid()) :: pid()
  def hold_presence(topic, key, meta, dest) do
    spawn(fn ->
      {:ok, _ref} = Presence.track(topic, key, meta)
      send(dest, {:tracked, key})
      Process.sleep(:infinity)
    end)
  end

  @doc "Creates a forum, a user and a topic on this node. Returns their ids."
  @spec seed_topic() :: {pos_integer(), pos_integer()}
  def seed_topic do
    {:ok, forum} = Board.create_forum(%{name: "Cluster #{unique()}"})
    {:ok, user} = Board.create_user(%{username: "seed#{unique()}"})

    {:ok, topic, _post} =
      Board.create_topic(%{
        forum_id: forum.id,
        user_id: user.id,
        title: "Across the cluster",
        body: "Opening post."
      })

    {forum.id, topic.id}
  end

  @doc "Writes a reply on this node and returns its id."
  @spec reply(pos_integer(), String.t()) :: pos_integer()
  def reply(topic_id, body) do
    {:ok, user} = Board.create_user(%{username: "reply#{unique()}"})
    {:ok, post} = Board.create_post(%{topic_id: topic_id, user_id: user.id, body: body})
    post.id
  end

  defp forward(dest) do
    receive do
      message ->
        send(dest, {:relayed, message})
        forward(dest)
    end
  end

  defp unique, do: System.unique_integer([:positive])
end
