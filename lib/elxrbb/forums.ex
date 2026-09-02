defmodule ElxrBB.Forums do
  @moduledoc """
  The Forums context: forums hold topics, topics hold replies.

  Reading is public — anyone, signed in or not, can browse. Writing always
  goes through a `%User{}`: the caller passes the author explicitly rather
  than the context reaching for a global current user, and the `*_owner?/2`
  predicates answer "may this user edit that post?" for the UI and the
  LiveViews alike.
  """

  import Ecto.Query, warn: false

  alias ElxrBB.Accounts.User
  alias ElxrBB.Repo
  alias ElxrBB.Forums.{Forum, Reply, Topic}

  ## Forums

  @doc """
  Lists forums alphabetically, each with a `:topics_count`.
  """
  @spec list_forums() :: [Forum.t()]
  def list_forums do
    topic_counts =
      from(t in Topic, group_by: t.forum_id, select: %{forum_id: t.forum_id, count: count(t.id)})

    from(f in Forum,
      left_join: c in subquery(topic_counts),
      on: c.forum_id == f.id,
      order_by: [asc: f.name],
      select: %{f | topics_count: coalesce(c.count, 0)}
    )
    |> Repo.all()
  end

  @doc """
  Gets a single forum. Raises `Ecto.NoResultsError` if it does not exist.
  """
  @spec get_forum!(term()) :: Forum.t()
  def get_forum!(id), do: Repo.get!(Forum, id)

  @doc "Creates a forum."
  @spec create_forum(map()) :: {:ok, Forum.t()} | {:error, Ecto.Changeset.t()}
  def create_forum(attrs) do
    %Forum{}
    |> Forum.changeset(attrs)
    |> Repo.insert()
  end

  @doc "Updates a forum."
  @spec update_forum(Forum.t(), map()) :: {:ok, Forum.t()} | {:error, Ecto.Changeset.t()}
  def update_forum(%Forum{} = forum, attrs) do
    forum
    |> Forum.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a forum, and with it every topic and reply it contains.
  """
  @spec delete_forum(Forum.t()) :: {:ok, Forum.t()} | {:error, Ecto.Changeset.t()}
  def delete_forum(%Forum{} = forum), do: Repo.delete(forum)

  @doc "Returns an `%Ecto.Changeset{}` for tracking forum changes."
  @spec change_forum(Forum.t(), map()) :: Ecto.Changeset.t()
  def change_forum(%Forum{} = forum, attrs \\ %{}), do: Forum.changeset(forum, attrs)

  ## Topics

  @doc """
  Lists a forum's topics, most recently active first, with their author and
  reply count preloaded.
  """
  @spec list_topics(Forum.t() | term()) :: [Topic.t()]
  def list_topics(%Forum{id: forum_id}), do: list_topics(forum_id)

  def list_topics(forum_id) do
    from(t in topics_with_counts(), where: t.forum_id == ^forum_id)
    |> Repo.all()
  end

  @doc """
  Lists the most recent topics across every forum, newest first.
  """
  @spec list_recent_topics(pos_integer()) :: [Topic.t()]
  def list_recent_topics(limit \\ 10) do
    from(t in topics_with_counts(), limit: ^limit, preload: [:forum])
    |> Repo.all()
  end

  # Topics decorated with the two virtual fields the listings need, ordered by
  # the most recent post in the thread so busy topics float to the top.
  defp topics_with_counts do
    reply_stats =
      from(r in Reply,
        group_by: r.topic_id,
        select: %{topic_id: r.topic_id, count: count(r.id), last_posted_at: max(r.inserted_at)}
      )

    from(t in Topic,
      left_join: s in subquery(reply_stats),
      on: s.topic_id == t.id,
      order_by: [desc: coalesce(s.last_posted_at, t.inserted_at), desc: t.id],
      preload: [:user],
      select: %{
        t
        | replies_count: coalesce(s.count, 0),
          # The aggregate loses its Ecto type on the way through the subquery,
          # so say so explicitly or the virtual field comes back naive.
          last_posted_at: type(coalesce(s.last_posted_at, t.inserted_at), :utc_datetime)
      }
    )
  end

  @doc """
  Gets a topic with its forum and author preloaded.

  Raises `Ecto.NoResultsError` if it does not exist.
  """
  @spec get_topic!(term()) :: Topic.t()
  def get_topic!(id) do
    Topic
    |> Repo.get!(id)
    |> Repo.preload([:forum, :user])
  end

  @doc """
  Creates a topic in `forum`, authored by `user`.
  """
  @spec create_topic(Forum.t(), User.t(), map()) ::
          {:ok, Topic.t()} | {:error, Ecto.Changeset.t()}
  def create_topic(%Forum{} = forum, %User{} = user, attrs) do
    %Topic{forum_id: forum.id, user_id: user.id}
    |> Topic.changeset(attrs)
    |> Repo.insert()
    |> preload_after_write([:forum, :user])
  end

  @doc """
  Updates a topic. The caller is responsible for checking `topic_owner?/2`.
  """
  @spec update_topic(Topic.t(), map()) :: {:ok, Topic.t()} | {:error, Ecto.Changeset.t()}
  def update_topic(%Topic{} = topic, attrs) do
    topic
    |> Topic.changeset(attrs)
    |> Repo.update()
    |> preload_after_write([:forum, :user])
  end

  @doc "Deletes a topic and its replies."
  @spec delete_topic(Topic.t()) :: {:ok, Topic.t()} | {:error, Ecto.Changeset.t()}
  def delete_topic(%Topic{} = topic), do: Repo.delete(topic)

  @doc "Returns an `%Ecto.Changeset{}` for tracking topic changes."
  @spec change_topic(Topic.t(), map()) :: Ecto.Changeset.t()
  def change_topic(%Topic{} = topic, attrs \\ %{}), do: Topic.changeset(topic, attrs)

  @doc """
  Returns true when `user` wrote `topic`. Anonymous visitors never own posts.
  """
  @spec topic_owner?(Topic.t(), User.t() | nil) :: boolean()
  def topic_owner?(%Topic{user_id: user_id}, %User{id: user_id}), do: true
  def topic_owner?(_topic, _user), do: false

  ## Replies

  @doc """
  Lists a topic's replies oldest first, with authors preloaded.
  """
  @spec list_replies(Topic.t() | term()) :: [Reply.t()]
  def list_replies(%Topic{id: topic_id}), do: list_replies(topic_id)

  def list_replies(topic_id) do
    from(r in Reply,
      where: r.topic_id == ^topic_id,
      order_by: [asc: r.inserted_at, asc: r.id],
      preload: [:user]
    )
    |> Repo.all()
  end

  @doc """
  Gets a reply with its topic and author preloaded.

  Raises `Ecto.NoResultsError` if it does not exist.
  """
  @spec get_reply!(term()) :: Reply.t()
  def get_reply!(id) do
    Reply
    |> Repo.get!(id)
    |> Repo.preload([:topic, :user])
  end

  @doc """
  Creates a reply to `topic`, authored by `user`.
  """
  @spec create_reply(Topic.t(), User.t(), map()) ::
          {:ok, Reply.t()} | {:error, Ecto.Changeset.t()}
  def create_reply(%Topic{} = topic, %User{} = user, attrs) do
    %Reply{topic_id: topic.id, user_id: user.id}
    |> Reply.changeset(attrs)
    |> Repo.insert()
    |> preload_after_write([:user])
  end

  @doc """
  Updates a reply. The caller is responsible for checking `reply_owner?/2`.
  """
  @spec update_reply(Reply.t(), map()) :: {:ok, Reply.t()} | {:error, Ecto.Changeset.t()}
  def update_reply(%Reply{} = reply, attrs) do
    reply
    |> Reply.changeset(attrs)
    |> Repo.update()
    |> preload_after_write([:user])
  end

  @doc "Deletes a reply."
  @spec delete_reply(Reply.t()) :: {:ok, Reply.t()} | {:error, Ecto.Changeset.t()}
  def delete_reply(%Reply{} = reply), do: Repo.delete(reply)

  @doc "Returns an `%Ecto.Changeset{}` for tracking reply changes."
  @spec change_reply(Reply.t(), map()) :: Ecto.Changeset.t()
  def change_reply(%Reply{} = reply, attrs \\ %{}), do: Reply.changeset(reply, attrs)

  @doc """
  Returns true when `user` wrote `reply`. Anonymous visitors never own posts.
  """
  @spec reply_owner?(Reply.t(), User.t() | nil) :: boolean()
  def reply_owner?(%Reply{user_id: user_id}, %User{id: user_id}), do: true
  def reply_owner?(_reply, _user), do: false

  defp preload_after_write({:ok, struct}, assocs), do: {:ok, Repo.preload(struct, assocs)}
  defp preload_after_write({:error, _changeset} = error, _assocs), do: error
end
