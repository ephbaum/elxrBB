defmodule ElxrBB.Board.Server do
  @moduledoc """
  The process that holds the current board.

  It handles one request at a time, so two people can never change the same board
  at once. The rules are all in `ElxrBB.Board`; this module only decides who holds
  the result.

  The functions that change something return `{:ok, record}`. The new board stays
  in the process.
  """

  use GenServer

  alias ElxrBB.Board
  alias ElxrBB.Board.{Forum, Post, Topic, User}

  @type server :: GenServer.server()

  ## Client: these run in the process that asks.

  @doc "Starts a server with an empty board. Pass `:name` to register it."
  @spec start_link(GenServer.options()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, nil, opts)
  end

  @spec create_user(server(), map()) :: {:ok, User.t()} | Board.invalid()
  def create_user(server, attrs) when is_map(attrs) do
    GenServer.call(server, {:create_user, attrs})
  end

  @spec create_forum(server(), map()) :: {:ok, Forum.t()} | Board.invalid()
  def create_forum(server, attrs) when is_map(attrs) do
    GenServer.call(server, {:create_forum, attrs})
  end

  @spec create_topic(server(), Board.id(), Board.id(), map()) ::
          {:ok, Topic.t()} | Board.invalid() | Board.not_found()
  def create_topic(server, forum_id, user_id, attrs) when is_map(attrs) do
    GenServer.call(server, {:create_topic, forum_id, user_id, attrs})
  end

  @spec create_post(server(), Board.id(), Board.id(), map()) ::
          {:ok, Post.t()} | Board.invalid() | Board.not_found()
  def create_post(server, topic_id, user_id, attrs) when is_map(attrs) do
    GenServer.call(server, {:create_post, topic_id, user_id, attrs})
  end

  @spec fetch_user(server(), Board.id()) :: {:ok, User.t()} | Board.not_found()
  def fetch_user(server, id), do: GenServer.call(server, {:fetch_user, id})

  @spec fetch_forum(server(), Board.id()) :: {:ok, Forum.t()} | Board.not_found()
  def fetch_forum(server, id), do: GenServer.call(server, {:fetch_forum, id})

  @spec fetch_topic(server(), Board.id()) :: {:ok, Topic.t()} | Board.not_found()
  def fetch_topic(server, id), do: GenServer.call(server, {:fetch_topic, id})

  @spec list_forums(server()) :: [Forum.t()]
  def list_forums(server), do: GenServer.call(server, :list_forums)

  @spec list_topics(server(), Board.id()) :: [Topic.t()]
  def list_topics(server, forum_id), do: GenServer.call(server, {:list_topics, forum_id})

  @spec list_posts(server(), Board.id()) :: [Post.t()]
  def list_posts(server, topic_id), do: GenServer.call(server, {:list_posts, topic_id})

  ## Server: these run in the process that holds the board.

  @impl true
  def init(nil), do: {:ok, Board.new()}

  @impl true
  def handle_call({:create_user, attrs}, _from, board) do
    board |> Board.create_user(attrs) |> keep(board)
  end

  def handle_call({:create_forum, attrs}, _from, board) do
    board |> Board.create_forum(attrs) |> keep(board)
  end

  def handle_call({:create_topic, forum_id, user_id, attrs}, _from, board) do
    board |> Board.create_topic(forum_id, user_id, attrs) |> keep(board)
  end

  def handle_call({:create_post, topic_id, user_id, attrs}, _from, board) do
    board |> Board.create_post(topic_id, user_id, attrs) |> keep(board)
  end

  def handle_call({:fetch_user, id}, _from, board) do
    {:reply, Board.fetch_user(board, id), board}
  end

  def handle_call({:fetch_forum, id}, _from, board) do
    {:reply, Board.fetch_forum(board, id), board}
  end

  def handle_call({:fetch_topic, id}, _from, board) do
    {:reply, Board.fetch_topic(board, id), board}
  end

  def handle_call(:list_forums, _from, board) do
    {:reply, Board.list_forums(board), board}
  end

  def handle_call({:list_topics, forum_id}, _from, board) do
    {:reply, Board.list_topics(board, forum_id), board}
  end

  def handle_call({:list_posts, topic_id}, _from, board) do
    {:reply, Board.list_posts(board, topic_id), board}
  end

  # A change that worked replaces the board. One that failed leaves it alone.
  defp keep({:ok, record, board}, _old_board), do: {:reply, {:ok, record}, board}
  defp keep({:error, reason}, board), do: {:reply, {:error, reason}, board}
end
