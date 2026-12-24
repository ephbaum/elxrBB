defmodule ElxrBB.Board do
  @moduledoc """
  A whole bulletin board, held in one value.

  Every function takes a board and returns a result. The ones that change
  something return `{:ok, record, board}`, where `board` is a new value; the
  board that was passed in is untouched.

  A board also remembers which records changed. Whoever saves them elsewhere calls
  `take_changes/1` to collect them, and `from_records/1` to rebuild the board.
  """

  alias ElxrBB.Board.{Forum, Post, Topic, User, Validation}

  defstruct next_id: 1, users: %{}, forums: %{}, topics: %{}, posts: %{}, changes: %{}

  @type id :: pos_integer()
  @type kind :: :user | :forum | :topic
  @type t :: %__MODULE__{
          next_id: id(),
          users: %{id() => User.t()},
          forums: %{id() => Forum.t()},
          topics: %{id() => Topic.t()},
          posts: %{id() => Post.t()},
          changes: %{id() => board_record()}
        }
  @type board_record :: User.t() | Forum.t() | Topic.t() | Post.t()
  @type not_found :: {:error, {:not_found, kind()}}
  @type invalid :: {:error, Validation.errors()}

  @doc "Returns an empty board."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "Builds a board from records that were saved earlier, in any order."
  @spec from_records([board_record()]) :: t()
  def from_records(records) do
    board = Enum.reduce(records, new(), &put(&2, &1))
    last_id = records |> Enum.map(& &1.id) |> Enum.max(fn -> 0 end)

    %{board | next_id: last_id + 1, changes: %{}}
  end

  @doc "Returns the records that changed since the last call, and forgets them."
  @spec take_changes(t()) :: {[board_record()], t()}
  def take_changes(board), do: {Map.values(board.changes), %{board | changes: %{}}}

  @doc "Adds a user. Usernames that differ only by case count as the same name."
  @spec create_user(t(), map()) :: {:ok, User.t(), t()} | invalid()
  def create_user(board, attrs) do
    with {:ok, user} <- User.new(attrs),
         :ok <- ensure_username_free(board, user.username) do
      {user, board} = insert(board, user)
      {:ok, user, board}
    end
  end

  @doc "Adds a forum. Names that produce the same slug count as the same name."
  @spec create_forum(t(), map()) :: {:ok, Forum.t(), t()} | invalid()
  def create_forum(board, attrs) do
    with {:ok, forum} <- Forum.new(attrs),
         :ok <- ensure_slug_free(board, forum.slug) do
      {forum, board} = insert(board, forum)
      {:ok, forum, board}
    end
  end

  @doc """
  Starts a topic. `attrs` holds the `:title` and the `:body` of the opening post.

  A topic without a post never exists: both are checked before either is stored.
  """
  @spec create_topic(t(), id(), id(), map()) :: {:ok, Topic.t(), t()} | invalid() | not_found()
  def create_topic(board, forum_id, user_id, attrs) do
    with {:ok, _forum} <- fetch_forum(board, forum_id),
         {:ok, _user} <- fetch_user(board, user_id),
         {:ok, topic} <- Topic.new(attrs),
         {:ok, post} <- Post.new(attrs) do
      {topic, board} = insert(board, %{topic | forum_id: forum_id, user_id: user_id})
      {post, board} = add_post(board, topic, user_id, post)
      {:ok, %{topic | last_post_id: post.id}, board}
    end
  end

  @doc "Replies to a topic."
  @spec create_post(t(), id(), id(), map()) :: {:ok, Post.t(), t()} | invalid() | not_found()
  def create_post(board, topic_id, user_id, attrs) do
    with {:ok, topic} <- fetch_topic(board, topic_id),
         {:ok, _user} <- fetch_user(board, user_id),
         {:ok, post} <- Post.new(attrs) do
      {post, board} = add_post(board, topic, user_id, post)
      {:ok, post, board}
    end
  end

  @spec fetch_user(t(), id()) :: {:ok, User.t()} | not_found()
  def fetch_user(board, id), do: fetch(board.users, :user, id)

  @spec fetch_forum(t(), id()) :: {:ok, Forum.t()} | not_found()
  def fetch_forum(board, id), do: fetch(board.forums, :forum, id)

  @spec fetch_topic(t(), id()) :: {:ok, Topic.t()} | not_found()
  def fetch_topic(board, id), do: fetch(board.topics, :topic, id)

  @doc "Lists forums, oldest first."
  @spec list_forums(t()) :: [Forum.t()]
  def list_forums(board) do
    board.forums |> Map.values() |> Enum.sort_by(& &1.id)
  end

  @doc "Lists a forum's topics, the most recently posted in first."
  @spec list_topics(t(), id()) :: [Topic.t()]
  def list_topics(board, forum_id) do
    board.topics
    |> Map.values()
    |> Enum.filter(&(&1.forum_id == forum_id))
    |> sort_topics()
  end

  @doc "Puts the most recently posted in topic first."
  @spec sort_topics([Topic.t()]) :: [Topic.t()]
  def sort_topics(topics), do: Enum.sort_by(topics, & &1.last_post_id, :desc)

  @doc "Lists a topic's posts, oldest first."
  @spec list_posts(t(), id()) :: [Post.t()]
  def list_posts(board, topic_id) do
    board.posts
    |> Map.values()
    |> Enum.filter(&(&1.topic_id == topic_id))
    |> Enum.sort_by(& &1.id)
  end

  defp fetch(records, kind, id) do
    case records do
      %{^id => record} -> {:ok, record}
      %{} -> {:error, {:not_found, kind}}
    end
  end

  defp insert(board, record) do
    record = %{record | id: board.next_id, inserted_at: DateTime.utc_now()}
    {record, put(%{board | next_id: board.next_id + 1}, record)}
  end

  # Every change to a board goes through here, so none can be missed.
  defp put(board, record) do
    board
    |> Map.update!(key(record), &Map.put(&1, record.id, record))
    |> Map.update!(:changes, &Map.put(&1, record.id, record))
  end

  defp key(%User{}), do: :users
  defp key(%Forum{}), do: :forums
  defp key(%Topic{}), do: :topics
  defp key(%Post{}), do: :posts

  defp add_post(board, topic, user_id, post) do
    {post, board} = insert(board, %{post | topic_id: topic.id, user_id: user_id})
    {post, put(board, %{topic | last_post_id: post.id})}
  end

  defp ensure_username_free(board, username) do
    wanted = String.downcase(username)

    if Enum.any?(board.users, fn {_id, user} -> String.downcase(user.username) == wanted end) do
      {:error, [username: "has already been taken"]}
    else
      :ok
    end
  end

  defp ensure_slug_free(board, slug) do
    if Enum.any?(board.forums, fn {_id, forum} -> forum.slug == slug end) do
      {:error, [name: "has already been taken"]}
    else
      :ok
    end
  end
end
