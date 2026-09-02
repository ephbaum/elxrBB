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
  alias ElxrBB.Forums.{Forum, Reply, Topic, Vote}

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
  @spec list_topics(Forum.t() | term(), keyword()) :: [Topic.t()]
  def list_topics(forum, opts \\ [])

  def list_topics(%Forum{id: forum_id}, opts), do: list_topics(forum_id, opts)

  def list_topics(forum_id, opts) do
    from(t in topics_with_counts(Keyword.get(opts, :order_by, :activity)),
      where: t.forum_id == ^forum_id
    )
    |> Repo.all()
    |> decorate_topic_votes(Keyword.get(opts, :as))
  end

  @doc """
  Lists the most recent topics across every forum, newest first.
  """
  @spec list_recent_topics(pos_integer()) :: [Topic.t()]
  def list_recent_topics(limit \\ 10) do
    from(t in topics_with_counts(:activity), limit: ^limit, preload: [:forum])
    |> Repo.all()
  end

  # Topics decorated with the virtual fields the listings need, ordered either
  # by the most recent post in the thread (so busy topics float to the top) or
  # by score.
  defp topics_with_counts(order) do
    reply_stats =
      from(r in Reply,
        group_by: r.topic_id,
        select: %{topic_id: r.topic_id, count: count(r.id), last_posted_at: max(r.inserted_at)}
      )

    vote_stats =
      from(v in Vote,
        where: not is_nil(v.topic_id),
        group_by: v.topic_id,
        select: %{topic_id: v.topic_id, score: sum(v.value)}
      )

    query =
      from(t in Topic,
        left_join: s in subquery(reply_stats),
        on: s.topic_id == t.id,
        left_join: v in subquery(vote_stats),
        on: v.topic_id == t.id,
        preload: [:user],
        select: %{
          t
          | replies_count: coalesce(s.count, 0),
            score: coalesce(v.score, 0),
            # The aggregate loses its Ecto type on the way through the
            # subquery, so say so explicitly or the virtual field comes back
            # naive.
            last_posted_at: type(coalesce(s.last_posted_at, t.inserted_at), :utc_datetime)
        }
      )

    case order do
      :score ->
        from([t, s, v] in query, order_by: [desc: coalesce(v.score, 0), desc: t.id])

      :activity ->
        from([t, s, _v] in query,
          order_by: [desc: coalesce(s.last_posted_at, t.inserted_at), desc: t.id]
        )
    end
  end

  # `:as` names the reader, so the listing can show which way they voted.
  defp decorate_topic_votes(topics, nil), do: topics

  defp decorate_topic_votes(topics, %User{} = user) do
    %{mine: mine} = vote_tallies(:topic_id, Enum.map(topics, & &1.id), user)

    Enum.map(topics, &%{&1 | user_vote: Map.get(mine, &1.id)})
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
  Gets a reply by id, or `nil`. Use this when the id came from a client.
  """
  @spec get_reply(term()) :: Reply.t() | nil
  def get_reply(id), do: Repo.get(Reply, id)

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

  Pass `:parent` (a `%Reply{}` or its id) to nest the reply underneath an
  existing one. The new reply sits one level deeper than its parent; replying
  to something already at `Reply.max_depth/0` is refused rather than silently
  flattened.
  """
  @spec create_reply(Topic.t(), User.t(), map(), keyword()) ::
          {:ok, Reply.t()} | {:error, Ecto.Changeset.t()}
  def create_reply(%Topic{} = topic, %User{} = user, attrs, opts \\ []) do
    case resolve_parent(topic, Keyword.get(opts, :parent)) do
      {:ok, parent} ->
        %Reply{
          topic_id: topic.id,
          user_id: user.id,
          parent_id: parent && parent.id,
          depth: (parent && parent.depth + 1) || 0
        }
        |> Reply.changeset(attrs)
        |> Repo.insert()
        |> preload_after_write([:user])

      {:error, reason} ->
        {:error, reply_parent_error(attrs, reason)}
    end
  end

  defp resolve_parent(_topic, nil), do: {:ok, nil}

  defp resolve_parent(topic, %Reply{} = parent) do
    cond do
      parent.topic_id != topic.id -> {:error, :wrong_topic}
      parent.depth >= Reply.max_depth() -> {:error, :too_deep}
      true -> {:ok, parent}
    end
  end

  defp resolve_parent(topic, parent_id) do
    case Repo.get(Reply, parent_id) do
      nil -> {:error, :not_found}
      parent -> resolve_parent(topic, parent)
    end
  end

  defp reply_parent_error(attrs, reason) do
    message =
      case reason do
        :too_deep -> "this thread cannot be nested any deeper"
        :wrong_topic -> "does not belong to this topic"
        :not_found -> "does not exist"
      end

    %Reply{}
    |> Reply.changeset(attrs)
    |> Ecto.Changeset.add_error(:parent_id, message)
    |> Map.put(:action, :insert)
  end

  @doc """
  Loads a topic's replies as a tree, newest-last within each level.

  Every reply comes back with its `:children` populated, plus `:score`,
  `:descendants_count`, and — when `user` is given — that user's `:user_vote`.

  One query for the replies and one for the vote tallies, however deep the
  thread goes.
  """
  @spec list_reply_tree(Topic.t() | term(), User.t() | nil, keyword()) :: [Reply.t()]
  def list_reply_tree(topic, user \\ nil, opts \\ [])

  def list_reply_tree(%Topic{id: topic_id}, user, opts),
    do: list_reply_tree(topic_id, user, opts)

  def list_reply_tree(topic_id, user, opts) do
    replies = list_replies(topic_id)
    tallies = vote_tallies(:reply_id, Enum.map(replies, & &1.id), user)

    replies
    |> Enum.map(&apply_tally(&1, tallies))
    |> build_tree(Keyword.get(opts, :order_by, :oldest))
  end

  # Groups replies by parent, then walks down from the roots. The recursion is
  # bounded by Reply.max_depth/0 and touches each reply once.
  defp build_tree(replies, order) do
    by_parent = Enum.group_by(replies, & &1.parent_id)

    attach(Map.get(by_parent, nil, []), by_parent, order)
  end

  defp attach(replies, by_parent, order) do
    replies
    |> sort_siblings(order)
    |> Enum.map(fn reply ->
      children = attach(Map.get(by_parent, reply.id, []), by_parent, order)

      %{
        reply
        | children: children,
          descendants_count: Enum.reduce(children, length(children), &(&1.descendants_count + &2))
      }
    end)
  end

  # Ordering applies within each level: a highly rated reply rises among its
  # siblings but never jumps out from under its parent.
  defp sort_siblings(replies, :oldest), do: Enum.sort_by(replies, &{&1.inserted_at, &1.id})
  defp sort_siblings(replies, :newest), do: Enum.sort_by(replies, &{&1.inserted_at, &1.id}, :desc)
  defp sort_siblings(replies, :score), do: Enum.sort_by(replies, &{-&1.score, &1.id})

  @doc """
  The orders `list_reply_tree/3` accepts, as `{value, label}` pairs for a form.
  """
  @spec reply_orders() :: [{atom(), String.t()}]
  def reply_orders, do: [oldest: "Oldest first", newest: "Newest first", score: "Top rated"]

  ## Votes

  @doc """
  Records `user`'s vote on a topic or reply.

  `value` is `1` or `-1`. Casting the same vote twice removes it, which is how
  every voting UI people already use behaves. Returns the post with its
  refreshed `:score` and `:user_vote`.
  """
  @spec vote(Topic.t() | Reply.t(), User.t(), Vote.value()) ::
          {:ok, Topic.t() | Reply.t()} | {:error, Ecto.Changeset.t()}
  def vote(post, %User{} = user, value) when value in [-1, 1] do
    {field, id} = vote_target(post)

    result =
      case Repo.get_by(Vote, [{:user_id, user.id}, {field, id}]) do
        nil ->
          %Vote{user_id: user.id}
          |> Ecto.Changeset.change(%{field => id})
          |> Vote.changeset(%{value: value})
          |> Repo.insert()

        %Vote{value: ^value} = existing ->
          Repo.delete(existing)

        existing ->
          existing
          |> Vote.changeset(%{value: value})
          |> Repo.update()
      end

    case result do
      {:ok, _vote} -> {:ok, refresh_score(post, user)}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc """
  Removes `user`'s vote from a topic or reply, if there is one.
  """
  @spec unvote(Topic.t() | Reply.t(), User.t()) :: {:ok, Topic.t() | Reply.t()}
  def unvote(post, %User{} = user) do
    {field, id} = vote_target(post)

    Repo.delete_all(from(v in Vote, where: v.user_id == ^user.id and field(v, ^field) == ^id))

    {:ok, refresh_score(post, user)}
  end

  @doc """
  Fills `:score` and `:user_vote` on an already-loaded topic or reply.
  """
  @spec with_score(Topic.t() | Reply.t(), User.t() | nil) :: Topic.t() | Reply.t()
  def with_score(post, user \\ nil), do: refresh_score(post, user)

  defp refresh_score(post, user) do
    {field, id} = vote_target(post)
    apply_tally(post, vote_tallies(field, [id], user))
  end

  defp vote_target(%Topic{id: id}), do: {:topic_id, id}
  defp vote_target(%Reply{id: id}), do: {:reply_id, id}

  # One grouped query for the scores, and one for this user's own votes. Both
  # come back as maps keyed by post id, so decorating a list is a lookup each.
  defp vote_tallies(_field, [], _user), do: %{scores: %{}, mine: %{}}

  defp vote_tallies(field, ids, user) do
    scores =
      from(v in Vote,
        where: field(v, ^field) in ^ids,
        group_by: field(v, ^field),
        select: {field(v, ^field), sum(v.value)}
      )
      |> Repo.all()
      |> Map.new()

    mine =
      case user do
        %User{id: user_id} ->
          from(v in Vote,
            where: field(v, ^field) in ^ids and v.user_id == ^user_id,
            select: {field(v, ^field), v.value}
          )
          |> Repo.all()
          |> Map.new()

        _ ->
          %{}
      end

    %{scores: scores, mine: mine}
  end

  defp apply_tally(post, %{scores: scores, mine: mine}) do
    %{post | score: Map.get(scores, post.id, 0), user_vote: Map.get(mine, post.id)}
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
