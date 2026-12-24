defmodule ElxrBB.Board.Server do
  @moduledoc """
  The process that holds the current board, and the way to use it.

  Changes go through the process one at a time, so two people can never change the
  same board at once. The rules are all in `ElxrBB.Board`. Each change is saved in
  `ElxrBB.Board.Store`, and reading goes straight there without waiting. Then
  `ElxrBB.Events` announces it.

  One name identifies both the process and its table.
  """

  use GenServer

  alias ElxrBB.Board
  alias ElxrBB.Board.{Forum, Post, Store, Topic, User}
  alias ElxrBB.Events

  @type name :: atom()

  ## Changing: these run in the process that asks, and send the server a request.

  @doc "Starts a server for the board in the table `name`, which must exist."
  @spec start_link(name()) :: GenServer.on_start()
  def start_link(name) when is_atom(name) do
    GenServer.start_link(__MODULE__, name, name: name)
  end

  @spec create_user(name(), map()) :: {:ok, User.t()} | Board.invalid()
  def create_user(name, attrs) when is_map(attrs) do
    GenServer.call(name, {:create_user, attrs})
  end

  @spec create_forum(name(), map()) :: {:ok, Forum.t()} | Board.invalid()
  def create_forum(name, attrs) when is_map(attrs) do
    GenServer.call(name, {:create_forum, attrs})
  end

  @spec create_topic(name(), Board.id(), Board.id(), map()) ::
          {:ok, Topic.t()} | Board.invalid() | Board.not_found()
  def create_topic(name, forum_id, user_id, attrs) when is_map(attrs) do
    GenServer.call(name, {:create_topic, forum_id, user_id, attrs})
  end

  @spec create_post(name(), Board.id(), Board.id(), map()) ::
          {:ok, Post.t()} | Board.invalid() | Board.not_found()
  def create_post(name, topic_id, user_id, attrs) when is_map(attrs) do
    GenServer.call(name, {:create_post, topic_id, user_id, attrs})
  end

  @spec edit_post(name(), Board.id(), Board.id(), map()) ::
          {:ok, Post.t()} | Board.invalid() | Board.not_found() | Board.not_allowed()
  def edit_post(name, post_id, user_id, attrs) when is_map(attrs) do
    GenServer.call(name, {:edit_post, post_id, user_id, attrs})
  end

  @spec delete_post(name(), Board.id(), Board.id()) ::
          {:ok, Post.t()} | Board.not_found() | Board.not_allowed()
  def delete_post(name, post_id, user_id) do
    GenServer.call(name, {:delete_post, post_id, user_id})
  end

  @doc "Adds views to topics. `counts` maps the id of each topic to a number."
  @spec add_views(name(), %{Board.id() => pos_integer()}) :: :ok
  def add_views(name, counts) when is_map(counts) do
    GenServer.call(name, {:add_views, counts})
  end

  ## Reading: these also run in the process that asks, and skip the server.

  @spec fetch_user(name(), Board.id()) :: {:ok, User.t()} | Board.not_found()
  def fetch_user(name, id), do: fetch(name, User, :user, id)

  @spec fetch_forum(name(), Board.id()) :: {:ok, Forum.t()} | Board.not_found()
  def fetch_forum(name, id), do: fetch(name, Forum, :forum, id)

  @spec fetch_topic(name(), Board.id()) :: {:ok, Topic.t()} | Board.not_found()
  def fetch_topic(name, id), do: fetch(name, Topic, :topic, id)

  @doc "Finds a post. A deleted one is found, but has no text."
  @spec fetch_post(name(), Board.id()) :: {:ok, Post.t()} | Board.not_found()
  def fetch_post(name, id) do
    with {:ok, post} <- fetch(name, Post, :post, id), do: {:ok, Post.redact(post)}
  end

  @doc "Lists forums, oldest first."
  @spec list_forums(name()) :: [Forum.t()]
  def list_forums(name) do
    name |> Store.list(Forum) |> Enum.sort_by(& &1.id)
  end

  @doc "Lists a forum's topics, the most recently posted in first."
  @spec list_topics(name(), Board.id()) :: [Topic.t()]
  def list_topics(name, forum_id) do
    name |> Store.list(Topic, %{forum_id: forum_id}) |> Board.sort_topics()
  end

  @doc "Lists a topic's posts, oldest first. Deleted ones have no text."
  @spec list_posts(name(), Board.id()) :: [Post.t()]
  def list_posts(name, topic_id) do
    name |> Store.list(Post, %{topic_id: topic_id}) |> Board.present_posts()
  end

  defp fetch(name, module, kind, id) do
    with :error <- Store.fetch(name, module, id) do
      {:error, {:not_found, kind}}
    end
  end

  ## Server: these run in the process that holds the board.

  @impl true
  def init(name) do
    {:ok, %{table: name, board: name |> Store.all() |> Board.from_records()}}
  end

  @impl true
  def handle_call({:create_user, attrs}, _from, state) do
    state.board |> Board.create_user(attrs) |> keep(state)
  end

  def handle_call({:create_forum, attrs}, _from, state) do
    state.board |> Board.create_forum(attrs) |> keep(state)
  end

  def handle_call({:create_topic, forum_id, user_id, attrs}, _from, state) do
    state.board |> Board.create_topic(forum_id, user_id, attrs) |> keep(state)
  end

  def handle_call({:create_post, topic_id, user_id, attrs}, _from, state) do
    state.board |> Board.create_post(topic_id, user_id, attrs) |> keep(state)
  end

  def handle_call({:edit_post, post_id, user_id, attrs}, _from, state) do
    state.board |> Board.edit_post(post_id, user_id, attrs) |> keep(state)
  end

  def handle_call({:delete_post, post_id, user_id}, _from, state) do
    state.board |> Board.delete_post(post_id, user_id) |> keep(state)
  end

  def handle_call({:add_views, counts}, _from, state) do
    {:reply, :ok, save(state, Board.add_views(state.board, counts))}
  end

  # A change that worked is saved before anyone hears about it, so whoever does can
  # read it straight away. One that failed leaves everything alone.
  defp keep({:ok, record, board}, state), do: {:reply, {:ok, record}, save(state, board)}
  defp keep({:error, reason}, state), do: {:reply, {:error, reason}, state}

  defp save(state, board) do
    {changes, board} = Board.take_changes(board)
    {events, board} = Board.take_events(board)

    :ok = Store.put(state.table, changes)
    Enum.each(events, &Events.publish(state.table, &1))

    %{state | board: board}
  end
end
