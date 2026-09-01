defmodule ElxrBB.Presence.State do
  @moduledoc """
  The replicated data structure behind `ElxrBB.Presence`.

  Presence is stored as a map of *node slices*:

      %{node() => %{topic => %{key => %{ref => meta}}}}

  Every node writes only to its own slice and ships that slice to its peers, so
  two nodes can never disagree about the same entry -- there is nothing to
  resolve, which makes this a (very small) state-based CRDT whose merge is
  simply "take each node's word for its own slice". A node leaving the cluster
  is handled by dropping its slice wholesale, which is exactly the right
  behaviour: everyone connected through that node is gone too.

  Metas are keyed by a unique `ref` rather than stored in a list so the same
  user connected from three tabs produces three metas that can be removed
  independently.

  This module is pure. `ElxrBB.Presence` owns the process, the monitors and the
  replication; everything that decides *what the cluster believes* lives here
  and is tested without starting anything.
  """

  @type key :: term()
  @type topic :: term()
  @type meta :: map()
  @type slice :: %{topic() => %{key() => %{reference() => meta()}}}
  @type t :: %__MODULE__{slices: %{node() => slice()}}

  defstruct slices: %{}

  @doc "Returns an empty presence state."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Records `meta` for `key` on `topic`, owned by `node` and identified by `ref`.
  """
  @spec put(t(), node(), topic(), key(), reference(), meta()) :: t()
  def put(%__MODULE__{} = state, node, topic, key, ref, meta) do
    update_in_slice(state, node, topic, fn keys ->
      Map.update(keys, key, %{ref => meta}, &Map.put(&1, ref, meta))
    end)
  end

  @doc """
  Removes the meta identified by `ref`.

  Empty keys and empty topics are pruned so `list/2` never has to filter and a
  quiet board does not accumulate husks of every topic anyone ever visited.
  """
  @spec delete(t(), node(), topic(), key(), reference()) :: t()
  def delete(%__MODULE__{} = state, node, topic, key, ref) do
    update_in_slice(state, node, topic, fn keys ->
      case Map.fetch(keys, key) do
        {:ok, refs} ->
          case Map.delete(refs, ref) do
            empty when map_size(empty) == 0 -> Map.delete(keys, key)
            remaining -> Map.put(keys, key, remaining)
          end

        :error ->
          keys
      end
    end)
  end

  @doc """
  Replaces everything known about `node` with `slice`.

  This is what a full sync delivers when two nodes connect: the peer's slice is
  authoritative for the peer, so there is no merge to perform.
  """
  @spec replace_node(t(), node(), slice()) :: t()
  def replace_node(%__MODULE__{} = state, node, slice) when is_map(slice) do
    case prune(slice) do
      empty when map_size(empty) == 0 -> drop_node(state, node)
      pruned -> %{state | slices: Map.put(state.slices, node, pruned)}
    end
  end

  @doc "Forgets everything `node` told us, e.g. after `:nodedown`."
  @spec drop_node(t(), node()) :: t()
  def drop_node(%__MODULE__{} = state, node) do
    %{state | slices: Map.delete(state.slices, node)}
  end

  @doc "Returns this node's own slice, ready to ship to a peer."
  @spec slice(t(), node()) :: slice()
  def slice(%__MODULE__{} = state, node), do: Map.get(state.slices, node, %{})

  @doc """
  Returns the cluster-wide view of `topic` as `%{key => [meta]}`.

  A key present on more than one node -- the same user with a tab open against
  two servers -- comes back once, with the metas from every node concatenated.
  """
  @spec list(t(), topic()) :: %{key() => [meta()]}
  def list(%__MODULE__{} = state, topic) do
    Enum.reduce(state.slices, %{}, fn {_node, slice}, acc ->
      slice
      |> Map.get(topic, %{})
      |> Enum.reduce(acc, fn {key, refs}, acc ->
        Map.update(acc, key, Map.values(refs), &(&1 ++ Map.values(refs)))
      end)
    end)
  end

  @doc "Returns the number of distinct keys present on `topic`, cluster-wide."
  @spec count(t(), topic()) :: non_neg_integer()
  def count(%__MODULE__{} = state, topic), do: state |> list(topic) |> map_size()

  @doc "Returns whether `key` is present on `topic` anywhere in the cluster."
  @spec present?(t(), topic(), key()) :: boolean()
  def present?(%__MODULE__{} = state, topic, key) do
    Enum.any?(state.slices, fn {_node, slice} ->
      slice |> Map.get(topic, %{}) |> Map.has_key?(key)
    end)
  end

  @doc "Returns every topic that has at least one entry, cluster-wide."
  @spec topics(t()) :: [topic()]
  def topics(%__MODULE__{} = state) do
    state.slices
    |> Enum.flat_map(fn {_node, slice} -> Map.keys(slice) end)
    |> Enum.uniq()
  end

  defp update_in_slice(state, node, topic, fun) do
    slice = Map.get(state.slices, node, %{})
    keys = slice |> Map.get(topic, %{}) |> fun.()

    slice =
      case keys do
        empty when map_size(empty) == 0 -> Map.delete(slice, topic)
        keys -> Map.put(slice, topic, keys)
      end

    case slice do
      empty when map_size(empty) == 0 -> drop_node(state, node)
      slice -> %{state | slices: Map.put(state.slices, node, slice)}
    end
  end

  defp prune(slice) do
    slice
    |> Enum.reduce(%{}, fn {topic, keys}, acc ->
      keys = for {key, refs} <- keys, map_size(refs) > 0, into: %{}, do: {key, refs}
      if map_size(keys) == 0, do: acc, else: Map.put(acc, topic, keys)
    end)
  end
end
