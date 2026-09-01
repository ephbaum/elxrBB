defmodule ElxrBB.Board do
  @moduledoc """
  The board: users, forums, topics and posts.

  This is the only module the web layer needs. It validates input, writes
  through `ElxrBB.Board.Store`, keeps the hot counters in `ElxrBB.Counters`,
  and announces every change on `ElxrBB.PubSub` so that a LiveView showing a
  topic on one node updates when someone replies from another.

  ## Subscribing

  Two topic shapes carry board events:

      ElxrBB.Board.subscribe_to_forum(forum_id)
      # {:topic_created, %Topic{}} | {:topic_updated, %Topic{}}

      ElxrBB.Board.subscribe_to_topic(topic_id)
      # {:post_created, %Post{}} | {:post_updated, %Post{}} | {:post_deleted, %Post{}}

  Events carry the whole record. A subscriber that already has the list in
  memory can prepend rather than re-query, which is what makes a busy topic
  cheap to keep open.

  ## Counters

  View counts, post counts and topic counts are read from `ElxrBB.Counters`
  rather than from `SELECT count(*)`. `topic_view_count/1` and friends are ETS
  reads; the underlying totals are flushed to storage in batches.
  """

  alias ElxrBB.Board.{Forum, Post, Schema, Store, Topic, User}
  alias ElxrBB.{Counters, PubSub}

  @type errors :: Schema.errors()

  @draft_topic_id 0

  # ------------------------------------------------------------------ users --

  @doc """
  Registers a user.

  Returns `{:error, [username: "has already been taken"]}` on a collision, in
  the same shape as a validation failure, so a form renders both the same way.
  """
  @spec create_user(map()) :: {:ok, User.t()} | {:error, errors()}
  def create_user(attrs) do
    with {:ok, user} <- User.new(stamp(attrs)) do
      insert(:user, user)
    end
  end

  @doc "Fetches a user by id."
  @spec get_user(pos_integer()) :: {:ok, User.t()} | :error
  def get_user(id), do: store().fetch(:user, id)

  @doc "Fetches a user by username."
  @spec get_user_by_username(String.t()) :: {:ok, User.t()} | :error
  def get_user_by_username(username), do: store().fetch_by(:user, :username, username)

  @doc "Returns how many non-deleted posts `user_id` has written."
  @spec user_post_count(pos_integer()) :: non_neg_integer()
  def user_post_count(user_id), do: Counters.get({:user_posts, user_id})

  # ----------------------------------------------------------------- forums --

  @doc "Creates a forum."
  @spec create_forum(map()) :: {:ok, Forum.t()} | {:error, errors()}
  def create_forum(attrs) do
    with {:ok, forum} <- Forum.new(stamp(attrs)) do
      insert(:forum, forum)
    end
  end

  @doc "Returns every forum, ordered for display on the board index."
  @spec list_forums() :: [Forum.t()]
  def list_forums, do: store().list_forums()

  @doc "Fetches a forum by id."
  @spec get_forum(pos_integer()) :: {:ok, Forum.t()} | :error
  def get_forum(id), do: store().fetch(:forum, id)

  @doc "Fetches a forum by slug."
  @spec get_forum_by_slug(String.t()) :: {:ok, Forum.t()} | :error
  def get_forum_by_slug(slug), do: store().fetch_by(:forum, :slug, slug)

  @doc "Returns how many topics a forum holds."
  @spec forum_topic_count(pos_integer()) :: non_neg_integer()
  def forum_topic_count(forum_id), do: Counters.get({:forum_topics, forum_id})

  @doc "Returns how many posts a forum holds, across all its topics."
  @spec forum_post_count(pos_integer()) :: non_neg_integer()
  def forum_post_count(forum_id), do: Counters.get({:forum_posts, forum_id})

  @doc "Subscribes the caller to `{:topic_created, _}` and friends for a forum."
  @spec subscribe_to_forum(pos_integer()) :: :ok
  def subscribe_to_forum(forum_id), do: PubSub.subscribe(forum_topic(forum_id))

  # ----------------------------------------------------------------- topics --

  @doc """
  Starts a topic and writes its first post.

  Expects `:forum_id`, `:user_id`, `:title` and `:body`. The topic and its
  opening post are created together because a topic with no posts is not a
  thing a bulletin board should be able to represent.

  Returns `{:ok, topic, post}`.
  """
  @spec create_topic(map()) :: {:ok, Topic.t(), Post.t()} | {:error, errors()}
  def create_topic(attrs) do
    attrs = Schema.normalize(attrs)
    body = Map.get(attrs, :body)

    # The opening post is validated before the topic is written so that a
    # rejected body cannot leave an empty topic behind. `@draft_topic_id` is a
    # placeholder that only exists between these two lines.
    with {:ok, topic} <- Topic.new(stamp(attrs)),
         :ok <- ensure_forum_open(topic.forum_id),
         {:ok, draft} <-
           Post.new(stamp(%{topic_id: @draft_topic_id, user_id: topic.user_id, body: body})),
         {:ok, topic} <- insert(:topic, topic),
         {:ok, post} <- insert(:post, %{draft | topic_id: topic.id}) do
      {:ok, topic} = touch_last_post(topic.id, post)

      Counters.bump({:forum_topics, topic.forum_id})
      count_post(topic, post)

      PubSub.broadcast(forum_topic(topic.forum_id), {:topic_created, topic})
      {:ok, topic, post}
    end
  end

  @doc "Fetches a topic by id."
  @spec get_topic(pos_integer()) :: {:ok, Topic.t()} | :error
  def get_topic(id), do: store().fetch(:topic, id)

  @doc """
  Returns a page of topics in a forum: pinned first, then most recent activity.

  Options: `:limit`, `:offset`.
  """
  @spec list_topics(pos_integer(), keyword()) :: [Topic.t()]
  def list_topics(forum_id, opts \\ []), do: store().list_topics(forum_id, opts)

  @doc """
  Records a view of `topic_id` and returns the new count.

  This is the hot path -- it is an ETS increment, not a database write. See
  `ElxrBB.Counters` for why the number is allowed to be a few seconds behind
  durable storage.
  """
  @spec view_topic(pos_integer()) :: non_neg_integer()
  def view_topic(topic_id), do: Counters.bump({:topic_views, topic_id})

  @doc "Returns the view count for a topic."
  @spec topic_view_count(pos_integer()) :: non_neg_integer()
  def topic_view_count(topic_id), do: Counters.get({:topic_views, topic_id})

  @doc "Returns how many non-deleted posts a topic holds."
  @spec topic_post_count(pos_integer()) :: non_neg_integer()
  def topic_post_count(topic_id), do: Counters.get({:topic_posts, topic_id})

  @doc """
  Locks or unlocks a topic. Locking rejects further posts.
  """
  @spec set_topic_locked(pos_integer(), boolean()) :: {:ok, Topic.t()} | {:error, :not_found}
  def set_topic_locked(topic_id, locked?) when is_boolean(locked?) do
    update_topic(topic_id, &%{&1 | locked?: locked?})
  end

  @doc "Pins or unpins a topic to the top of its forum listing."
  @spec set_topic_pinned(pos_integer(), boolean()) :: {:ok, Topic.t()} | {:error, :not_found}
  def set_topic_pinned(topic_id, pinned?) when is_boolean(pinned?) do
    update_topic(topic_id, &%{&1 | pinned?: pinned?})
  end

  @doc "Subscribes the caller to `{:post_created, _}` and friends for a topic."
  @spec subscribe_to_topic(pos_integer()) :: :ok
  def subscribe_to_topic(topic_id), do: PubSub.subscribe(topic_topic(topic_id))

  # ------------------------------------------------------------------ posts --

  @doc """
  Adds a reply to a topic.

  Expects `:topic_id`, `:user_id` and `:body`; `:parent_id` threads the reply
  under another post. Refuses to post into a locked topic or a locked forum.
  """
  @spec create_post(map()) :: {:ok, Post.t()} | {:error, errors() | :not_found | :locked}
  def create_post(attrs) do
    with {:ok, post} <- Post.new(stamp(attrs)),
         {:ok, topic} <- fetch_open_topic(post.topic_id),
         :ok <- ensure_forum_open(topic.forum_id),
         :ok <- ensure_parent(post),
         {:ok, post} <- insert(:post, post) do
      {:ok, topic} = touch_last_post(topic.id, post)

      count_post(topic, post)

      PubSub.broadcast(topic_topic(topic.id), {:post_created, post})
      PubSub.broadcast(forum_topic(topic.forum_id), {:topic_updated, topic})
      {:ok, post}
    end
  end

  @doc "Fetches a post by id."
  @spec get_post(pos_integer()) :: {:ok, Post.t()} | :error
  def get_post(id), do: store().fetch(:post, id)

  @doc """
  Returns a page of posts in a topic, oldest first.

  Options: `:limit`, `:offset`, `:include_deleted`.
  """
  @spec list_posts(pos_integer(), keyword()) :: [Post.t()]
  def list_posts(topic_id, opts \\ []), do: store().list_posts(topic_id, opts)

  @doc """
  Rewrites the body of a post and stamps `:edited_at`.
  """
  @spec edit_post(pos_integer(), String.t()) ::
          {:ok, Post.t()} | {:error, errors() | :not_found}
  def edit_post(post_id, body) do
    with {:ok, post} <- fetch_post(post_id),
         {:ok, _valid} <- Post.new(%{post | body: body} |> Map.from_struct()),
         {:ok, post} <-
           store().update(:post, post_id, &%{&1 | body: String.trim(body), edited_at: now()}) do
      PubSub.broadcast(topic_topic(post.topic_id), {:post_updated, post})
      {:ok, post}
    end
  end

  @doc """
  Soft-deletes a post: the row stays, `:deleted_at` is stamped, and the thread
  keeps its shape for any replies hanging off it.
  """
  @spec delete_post(pos_integer()) :: {:ok, Post.t()} | {:error, :not_found}
  def delete_post(post_id) do
    with {:ok, existing} <- fetch_post(post_id) do
      if Post.deleted?(existing) do
        {:ok, existing}
      else
        {:ok, post} = store().update(:post, post_id, &%{&1 | deleted_at: now()})

        with {:ok, topic} <- get_topic(post.topic_id) do
          Counters.bump({:topic_posts, topic.id}, -1)
          Counters.bump({:forum_posts, topic.forum_id}, -1)
        end

        Counters.bump({:user_posts, post.user_id}, -1)
        PubSub.broadcast(topic_topic(post.topic_id), {:post_deleted, post})
        {:ok, post}
      end
    end
  end

  # -------------------------------------------------------------- pubsub ids --

  @doc "The `ElxrBB.PubSub` topic carrying events for a forum."
  @spec forum_topic(pos_integer()) :: {:forum, pos_integer()}
  def forum_topic(forum_id), do: {:forum, forum_id}

  @doc "The `ElxrBB.PubSub` topic carrying events for a topic."
  @spec topic_topic(pos_integer()) :: {:topic, pos_integer()}
  def topic_topic(topic_id), do: {:topic, topic_id}

  # ---------------------------------------------------------------- private --

  defp store, do: Store.impl()

  defp insert(kind, record) do
    case store().insert(kind, record) do
      {:ok, record} -> {:ok, record}
      {:error, {:taken, field}} -> {:error, [{field, "has already been taken"}]}
    end
  end

  defp update_topic(topic_id, fun) do
    with {:ok, topic} <- store().update(:topic, topic_id, fun) do
      PubSub.broadcast(forum_topic(topic.forum_id), {:topic_updated, topic})
      {:ok, topic}
    end
  end

  defp touch_last_post(topic_id, post) do
    store().update(:topic, topic_id, fn topic ->
      %{topic | last_post_at: post.inserted_at, last_post_id: post.id}
    end)
  end

  defp count_post(topic, post) do
    Counters.bump({:topic_posts, topic.id})
    Counters.bump({:forum_posts, topic.forum_id})
    Counters.bump({:user_posts, post.user_id})
  end

  defp fetch_post(id) do
    case get_post(id) do
      {:ok, post} -> {:ok, post}
      :error -> {:error, :not_found}
    end
  end

  defp fetch_open_topic(topic_id) do
    case get_topic(topic_id) do
      {:ok, %Topic{locked?: true}} -> {:error, :locked}
      {:ok, topic} -> {:ok, topic}
      :error -> {:error, :not_found}
    end
  end

  defp ensure_forum_open(forum_id) do
    case get_forum(forum_id) do
      {:ok, %Forum{locked?: true}} -> {:error, :locked}
      {:ok, _forum} -> :ok
      :error -> {:error, :not_found}
    end
  end

  defp ensure_parent(%Post{parent_id: nil}), do: :ok

  defp ensure_parent(%Post{parent_id: parent_id, topic_id: topic_id}) do
    case get_post(parent_id) do
      {:ok, %Post{topic_id: ^topic_id}} -> :ok
      _other -> {:error, [parent_id: "must be a post in the same topic"]}
    end
  end

  defp stamp(attrs) do
    attrs |> Schema.normalize() |> Map.put_new(:inserted_at, now())
  end

  defp now, do: DateTime.utc_now()
end
