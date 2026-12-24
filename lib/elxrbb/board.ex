defmodule ElxrBB.Board do
  @moduledoc """
  A whole bulletin board, held in one value.

  Every function takes a board and returns a result. The ones that change
  something return `{:ok, record, board}`, where `board` is a new value; the
  board that was passed in is untouched.

  A board also remembers which records changed. Whoever saves them elsewhere calls
  `take_changes/1` to collect them, and `from_records/1` to rebuild the board. In the
  same way, `take_events/1` collects what happened, for whoever announces it.
  """

  alias ElxrBB.Board.{Event, Forum, Post, Topic, User, Validation}

  defstruct next_id: 1, users: %{}, forums: %{}, topics: %{}, posts: %{}, changes: %{}, events: []

  @type id :: pos_integer()
  @type kind :: :user | :forum | :topic | :post
  @type t :: %__MODULE__{
          next_id: id(),
          users: %{id() => User.t()},
          forums: %{id() => Forum.t()},
          topics: %{id() => Topic.t()},
          posts: %{id() => Post.t()},
          changes: %{id() => board_record()},
          events: [Event.t()]
        }
  @type board_record :: User.t() | Forum.t() | Topic.t() | Post.t()
  @type not_found :: {:error, {:not_found, kind()}}
  @type not_allowed :: {:error, :not_allowed}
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

  @doc "Returns what happened since the last call, oldest first, and forgets it."
  @spec take_events(t()) :: {[Event.t()], t()}
  def take_events(board), do: {Enum.reverse(board.events), %{board | events: []}}

  @doc "Adds a user. Usernames that differ only by case count as the same name."
  @spec create_user(t(), map()) :: {:ok, User.t(), t()} | invalid()
  def create_user(board, attrs) do
    with {:ok, user} <- User.new(attrs),
         :ok <- ensure_username_free(board, user.username) do
      {user, board} = insert(board, user)
      {:ok, user, announce(board, :user_joined, user.id, user)}
    end
  end

  @doc "Adds a forum. Names that produce the same slug count as the same name."
  @spec create_forum(t(), map()) :: {:ok, Forum.t(), t()} | invalid()
  def create_forum(board, attrs) do
    with {:ok, forum} <- Forum.new(attrs),
         :ok <- ensure_slug_free(board, forum.slug) do
      {forum, board} = insert(board, forum)
      {:ok, forum, announce(board, :forum_created, nil, forum)}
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
      {:ok, topic} = fetch_topic(board, post.topic_id)
      {:ok, topic, announce(board, :topic_started, user_id, topic)}
    end
  end

  @doc """
  Replies to a topic.

  To answer another post, pass its id as `:parent_id`. It has to be in the same
  topic and not deleted.
  """
  @spec create_post(t(), id(), id(), map()) :: {:ok, Post.t(), t()} | invalid() | not_found()
  def create_post(board, topic_id, user_id, attrs) do
    with {:ok, topic} <- fetch_topic(board, topic_id),
         {:ok, _user} <- fetch_user(board, user_id),
         {:ok, post} <- Post.new(attrs),
         :ok <- ensure_parent(board, topic_id, post.parent_id) do
      {post, board} = add_post(board, topic, user_id, post)
      {:ok, post, announce(board, :reply_posted, user_id, post)}
    end
  end

  @doc "Changes the text of a post. Only its author may do this."
  @spec edit_post(t(), id(), id(), map()) ::
          {:ok, Post.t(), t()} | invalid() | not_found() | not_allowed()
  def edit_post(board, post_id, user_id, attrs) do
    with {:ok, post} <- fetch_live_post(board, post_id),
         :ok <- ensure_author(post, user_id),
         {:ok, post} <- Post.edit(post, attrs) do
      {:ok, post, board |> put(post) |> announce(:post_edited, user_id, post)}
    end
  end

  @doc "Deletes a post, leaving its place in the topic. Only its author may do this."
  @spec delete_post(t(), id(), id()) :: {:ok, Post.t(), t()} | not_found() | not_allowed()
  def delete_post(board, post_id, user_id) do
    with {:ok, post} <- fetch_live_post(board, post_id),
         :ok <- ensure_author(post, user_id) do
      topic = Map.fetch!(board.topics, post.topic_id)

      board =
        board
        |> put(Post.delete(post))
        |> put(%{topic | post_count: topic.post_count - 1})

      {:ok, post} = fetch_post(board, post_id)
      {:ok, post, announce(board, :post_deleted, user_id, post)}
    end
  end

  @doc """
  Adds views to topics. `counts` maps the id of each topic to a number.

  Topics that do not exist are skipped. This is not an event: nobody did anything
  that another part of the forum should react to.
  """
  @spec add_views(t(), %{id() => pos_integer()}) :: t()
  def add_views(board, counts) do
    Enum.reduce(counts, board, fn {topic_id, count}, board ->
      case fetch_topic(board, topic_id) do
        {:ok, topic} -> put(board, %{topic | view_count: topic.view_count + count})
        {:error, _reason} -> board
      end
    end)
  end

  @spec fetch_user(t(), id()) :: {:ok, User.t()} | not_found()
  def fetch_user(board, id), do: fetch(board.users, :user, id)

  @spec fetch_forum(t(), id()) :: {:ok, Forum.t()} | not_found()
  def fetch_forum(board, id), do: fetch(board.forums, :forum, id)

  @spec fetch_topic(t(), id()) :: {:ok, Topic.t()} | not_found()
  def fetch_topic(board, id), do: fetch(board.topics, :topic, id)

  @doc "Finds a post. A deleted one is found, but has no text."
  @spec fetch_post(t(), id()) :: {:ok, Post.t()} | not_found()
  def fetch_post(board, id) do
    with {:ok, post} <- fetch(board.posts, :post, id), do: {:ok, Post.redact(post)}
  end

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

  @doc "Lists a topic's posts, oldest first. Deleted ones have no text."
  @spec list_posts(t(), id()) :: [Post.t()]
  def list_posts(board, topic_id) do
    board.posts
    |> Map.values()
    |> Enum.filter(&(&1.topic_id == topic_id))
    |> present_posts()
  end

  @doc "Puts the oldest post first, and hides the text of deleted ones."
  @spec present_posts([Post.t()]) :: [Post.t()]
  def present_posts(posts), do: posts |> Enum.sort_by(& &1.id) |> Enum.map(&Post.redact/1)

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

  defp announce(board, type, actor_id, record) do
    {forum_id, topic_id} = location(board, record)

    event = %Event{
      type: type,
      record: record,
      at: DateTime.utc_now(),
      actor_id: actor_id,
      forum_id: forum_id,
      topic_id: topic_id
    }

    %{board | events: [event | board.events]}
  end

  defp location(_board, %User{}), do: {nil, nil}
  defp location(_board, %Forum{id: id}), do: {id, nil}
  defp location(_board, %Topic{id: id, forum_id: forum_id}), do: {forum_id, id}
  defp location(board, %Post{topic_id: id}), do: location(board, Map.fetch!(board.topics, id))

  defp add_post(board, topic, user_id, post) do
    {post, board} = insert(board, %{post | topic_id: topic.id, user_id: user_id})
    topic = %{topic | last_post_id: post.id, post_count: topic.post_count + 1}
    {post, put(board, topic)}
  end

  defp fetch_live_post(board, id) do
    case fetch(board.posts, :post, id) do
      {:ok, %Post{deleted_at: nil} = post} -> {:ok, post}
      _ -> {:error, {:not_found, :post}}
    end
  end

  defp ensure_author(%Post{user_id: id}, id), do: :ok
  defp ensure_author(_post, _user_id), do: {:error, :not_allowed}

  defp ensure_parent(_board, _topic_id, nil), do: :ok

  defp ensure_parent(board, topic_id, parent_id) do
    case fetch_live_post(board, parent_id) do
      {:ok, %Post{topic_id: ^topic_id}} -> :ok
      _ -> {:error, [parent_id: "is not a post in this topic"]}
    end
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
