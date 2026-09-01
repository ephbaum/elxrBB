defmodule ElxrBB.Board.Store.ETS do
  @moduledoc """
  An in-memory `ElxrBB.Board.Store` backed by ETS.

  This is the store the test suite and `iex -S mix` run against, and it is a
  deliberate demonstration of the read/write split the rest of the system uses:

    * **Reads go straight to ETS** from the calling process. `fetch/2` and
      `list_topics/2` never message this server, so a thousand concurrent page
      renders run genuinely in parallel across all schedulers.

    * **Writes go through the server**, which gives them a total order for free.
      Two people replying to the same topic in the same millisecond both update
      `last_post_at`, and because the read-modify-write happens inside a single
      process, neither can read a value the other has already superseded.

  Ids come from `:ets.update_counter/3` on a sequence table rather than from
  the server, because id allocation needs atomicity, not ordering.

  Not durable, and `list_topics/2` sorts in the caller rather than in an index,
  so this is not the production store -- but it is the same interface, which is
  the point.
  """

  @behaviour ElxrBB.Board.Store

  use GenServer

  alias ElxrBB.Board.Store

  @kinds [:user, :forum, :topic, :post]
  @sequences __MODULE__.Sequences

  # Uniqueness rules enforced on insert, per kind.
  @unique %{user: [:username, :email], forum: [:slug]}

  # ---------------------------------------------------------------- client --

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl Store
  def next_id(kind) when kind in @kinds do
    :ets.update_counter(@sequences, kind, {2, 1}, {kind, 0})
  end

  @impl Store
  def insert(kind, record) when kind in @kinds do
    GenServer.call(__MODULE__, {:insert, kind, record})
  end

  @impl Store
  def update(kind, id, fun) when kind in @kinds and is_function(fun, 1) do
    GenServer.call(__MODULE__, {:update, kind, id, fun})
  end

  @impl Store
  def fetch(kind, id) when kind in @kinds do
    case :ets.lookup(table(kind), id) do
      [{^id, record}] -> {:ok, record}
      [] -> :error
    end
  end

  @impl Store
  def fetch_by(kind, field, value) when kind in @kinds do
    kind
    |> stream()
    |> Enum.find(&(Map.get(&1, field) == value))
    |> case do
      nil -> :error
      record -> {:ok, record}
    end
  end

  @impl Store
  def list_forums do
    :forum
    |> stream()
    |> Enum.sort_by(&{&1.position, &1.id})
  end

  @impl Store
  def list_topics(forum_id, opts \\ []) do
    :topic
    |> stream()
    |> Enum.filter(&(&1.forum_id == forum_id))
    |> Enum.sort_by(&topic_order/1)
    |> paginate(opts)
  end

  @impl Store
  def list_posts(topic_id, opts \\ []) do
    include_deleted? = Keyword.get(opts, :include_deleted, false)

    :post
    |> stream()
    |> Enum.filter(fn post ->
      post.topic_id == topic_id and (include_deleted? or is_nil(post.deleted_at))
    end)
    |> Enum.sort_by(& &1.id)
    |> paginate(opts)
  end

  @impl Store
  def count_topics(forum_id) do
    :topic |> stream() |> Enum.count(&(&1.forum_id == forum_id))
  end

  @impl Store
  def count_posts(topic_id) do
    :post
    |> stream()
    |> Enum.count(&(&1.topic_id == topic_id and is_nil(&1.deleted_at)))
  end

  @impl Store
  def reset, do: GenServer.call(__MODULE__, :reset)

  # ---------------------------------------------------------------- server --

  @impl GenServer
  def init(_opts) do
    for kind <- @kinds do
      :ets.new(table(kind), [:named_table, :set, :protected, read_concurrency: true])
    end

    :ets.new(@sequences, [:named_table, :set, :public, write_concurrency: true])

    {:ok, %{}}
  end

  @impl GenServer
  def handle_call({:insert, kind, record}, _from, state) do
    record = %{record | id: record.id || next_id(kind)}

    case taken(kind, record) do
      nil ->
        :ets.insert(table(kind), {record.id, record})
        {:reply, {:ok, record}, state}

      field ->
        {:reply, {:error, {:taken, field}}, state}
    end
  end

  def handle_call({:update, kind, id, fun}, _from, state) do
    case fetch(kind, id) do
      {:ok, record} ->
        updated = fun.(record)
        :ets.insert(table(kind), {id, updated})
        {:reply, {:ok, updated}, state}

      :error ->
        {:reply, {:error, :not_found}, state}
    end
  end

  def handle_call(:reset, _from, state) do
    for kind <- @kinds, do: :ets.delete_all_objects(table(kind))
    :ets.delete_all_objects(@sequences)
    {:reply, :ok, state}
  end

  # ---------------------------------------------------------------- private --

  defp table(:user), do: __MODULE__.Users
  defp table(:forum), do: __MODULE__.Forums
  defp table(:topic), do: __MODULE__.Topics
  defp table(:post), do: __MODULE__.Posts

  defp stream(kind) do
    kind |> table() |> :ets.tab2list() |> Enum.map(&elem(&1, 1))
  end

  defp taken(kind, record) do
    @unique
    |> Map.get(kind, [])
    |> Enum.find(fn field ->
      case Map.get(record, field) do
        nil ->
          false

        value ->
          match?({:ok, %{id: other}} when other != record.id, fetch_by(kind, field, value))
      end
    end)
  end

  # Pinned topics first, then the most recently active. `last_post_at` may be
  # nil on a topic whose first post is still being written, so fall back to the
  # id, which is monotonic.
  defp topic_order(topic) do
    stamp =
      case topic.last_post_at do
        nil -> 0
        at -> DateTime.to_unix(at, :microsecond)
      end

    {if(topic.pinned?, do: 0, else: 1), -stamp, -topic.id}
  end

  defp paginate(records, opts) do
    offset = Keyword.get(opts, :offset, 0)

    records
    |> Enum.drop(offset)
    |> then(fn records ->
      case Keyword.get(opts, :limit) do
        nil -> records
        limit -> Enum.take(records, limit)
      end
    end)
  end
end
