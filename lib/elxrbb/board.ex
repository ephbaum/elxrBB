defmodule ElxrBB.Board do
  @moduledoc """
  The bulletin board: every change that can be made to it, and every way to read it.

  A change runs in a database transaction, together with the jobs that it leads to.
  When it has been saved, `ElxrBB.Events` announces it.

  `ElxrBB.Board.Policy` has the rules about who may do what.
  """

  import Ecto.Query

  alias Ecto.Changeset
  alias ElxrBB.{Audit, Events, Repo}
  alias ElxrBB.Board.{Event, Forum, Policy, Post, Topic, User}

  @type id :: pos_integer()
  @type kind :: :user | :forum | :topic | :post
  @type board_record :: User.t() | Forum.t() | Topic.t() | Post.t()
  @type not_found :: {:error, {:not_found, kind()}}
  @type not_allowed :: {:error, :not_allowed}
  @type invalid :: {:error, Changeset.t()}

  ## Changing

  @doc """
  Adds a user. Usernames that differ only by case count as the same name.

  Pass a function as `also` to save something else with the user. It runs in the
  same transaction, and the user is not saved if it returns an error.
  """
  @spec create_user(map(), (User.t() -> {:ok, term()} | invalid())) ::
          {:ok, User.t()} | invalid()
  def create_user(attrs, also \\ fn _user -> {:ok, nil} end) do
    change(:user_joined, fn ->
      with {:ok, user} <- %User{} |> User.changeset(attrs) |> Repo.insert(),
           {:ok, _result} <- also.(user) do
        {:ok, {user, user}}
      end
    end)
  end

  @doc """
  Adds a forum. Names that produce the same slug count as the same name.

  This does not ask who you are. It is for seeds and `iex`. Pages use `open_forum/2`.
  """
  @spec create_forum(map()) :: {:ok, Forum.t()} | invalid()
  def create_forum(attrs) do
    change(:forum_created, fn ->
      with {:ok, forum} <- %Forum{} |> Forum.changeset(attrs) |> Repo.insert() do
        {:ok, {nil, forum}}
      end
    end)
  end

  @doc "Adds a forum on behalf of a user, who has to be an admin."
  @spec open_forum(id(), map()) :: {:ok, Forum.t()} | invalid() | not_found() | not_allowed()
  def open_forum(user_id, attrs) do
    change(:forum_created, fn ->
      with {:ok, user} <- fetch_user(user_id),
           :ok <- allow(user, :open_forum),
           {:ok, forum} <- %Forum{} |> Forum.changeset(attrs) |> Repo.insert() do
        {:ok, {user, forum}}
      end
    end)
  end

  @doc """
  Starts a topic. `attrs` holds the `:title` and the `:body` of the opening post.

  A topic without a post never exists: both are saved, or neither is.
  """
  @spec create_topic(id(), id(), map()) ::
          {:ok, Topic.t()} | invalid() | not_found() | not_allowed()
  def create_topic(forum_id, user_id, attrs) do
    change(:topic_started, fn ->
      with {:ok, forum} <- fetch_forum(forum_id),
           {:ok, user} <- fetch_user(user_id),
           :ok <- allow(user, :start_topic, forum),
           {:ok, topic} <- insert_topic(forum_id, user, attrs) do
        {:ok, {user, topic}}
      end
    end)
  end

  defp insert_topic(forum_id, user, attrs) do
    topic = %Topic{forum_id: forum_id, user_id: user.id}

    with {:ok, topic} <- topic |> Topic.changeset(attrs) |> Repo.insert(),
         {:ok, post} <- insert_post(topic, user, attrs) do
      {:ok, %{topic | user: user, last_post_id: post.id, post_count: 1}}
    end
  end

  @doc """
  Replies to a topic.

  To answer another post, pass its id as `:parent_id`. It has to be in the same
  topic and not deleted.
  """
  @spec create_post(id(), id(), map()) ::
          {:ok, Post.t()} | invalid() | not_found() | not_allowed()
  def create_post(topic_id, user_id, attrs) do
    change(:reply_posted, fn ->
      with {:ok, topic} <- fetch_topic(topic_id),
           {:ok, user} <- fetch_user(user_id),
           :ok <- allow(user, :reply, topic),
           {:ok, post} <- insert_post(topic, user, attrs) do
        {:ok, {user, post}}
      end
    end)
  end

  # The post and the numbers on its topic change together, or not at all. Two replies
  # may finish in either order, so the topic keeps the higher id. If a moderator has
  # locked the topic in the meantime, no row is updated, and the post is undone.
  defp insert_post(topic, user, attrs) do
    changeset =
      %Post{topic_id: topic.id, user_id: user.id}
      |> Post.changeset(attrs)
      |> validate_parent(topic.id)

    with {:ok, post} <- Repo.insert(changeset),
         {1, _} <- Repo.update_all(count_post(topic, user, post), []) do
      {:ok, %{post | topic: topic, user: user}}
    else
      {0, _} -> {:error, :not_allowed}
      error -> error
    end
  end

  defp count_post(topic, user, post) do
    from t in Topic,
      where: t.id == ^topic.id and (is_nil(t.locked_at) or ^Policy.staff?(user)),
      update: [
        inc: [post_count: 1],
        set: [last_post_id: fragment("GREATEST(?, ?)", t.last_post_id, ^post.id)]
      ]
  end

  defp validate_parent(changeset, topic_id) do
    Changeset.validate_change(changeset, :parent_id, fn :parent_id, id ->
      live = from p in Post, where: p.topic_id == ^topic_id and is_nil(p.deleted_at)

      if Repo.get(live, id), do: [], else: [parent_id: "is not a post in this topic"]
    end)
  end

  @doc "Changes the text of a post. Only its author may do this."
  @spec edit_post(id(), id(), map()) ::
          {:ok, Post.t()} | invalid() | not_found() | not_allowed()
  def edit_post(post_id, user_id, attrs) do
    change(:post_edited, fn ->
      with {:ok, user} <- fetch_user(user_id),
           {:ok, post} <- lock_post(post_id),
           :ok <- allow(user, :edit, post),
           {:ok, post} <- post |> Post.edit(attrs) |> Repo.update() do
        {:ok, {user, post}}
      end
    end)
  end

  @doc """
  Deletes a post, leaving its place in the topic.

  Its author may do this, and so may moderators, who have to give a reason.
  """
  @spec delete_post(id(), id(), String.t() | nil) ::
          {:ok, Post.t()} | invalid() | not_found() | not_allowed()
  def delete_post(post_id, user_id, reason \\ nil) do
    change(:post_deleted, reason, fn ->
      with {:ok, user} <- fetch_user(user_id),
           {:ok, post} <- lock_post(post_id),
           :ok <- allow(user, :delete, post),
           {:ok, post} <- post |> Post.delete(user) |> Repo.update() do
        Repo.update_all(from(t in Topic, where: t.id == ^post.topic_id), inc: [post_count: -1])
        {:ok, {user, Post.redact(post)}}
      end
    end)
  end

  # Nobody else can change the post until this transaction ends. Without the lock,
  # two requests to delete it could both succeed and count it twice.
  defp lock_post(post_id) do
    query = from p in Post, where: p.id == ^post_id and is_nil(p.deleted_at), lock: "FOR UPDATE"

    case Repo.one(query) do
      nil -> {:error, {:not_found, :post}}
      post -> {:ok, Repo.preload(post, [:user, :topic])}
    end
  end

  ## Moderating

  @doc "Locks a topic, so that only moderators can reply."
  @spec lock_topic(id(), id()) :: {:ok, Topic.t()} | not_found() | not_allowed()
  def lock_topic(topic_id, user_id) do
    set_lock(:topic_locked, topic_id, user_id, DateTime.utc_now())
  end

  @spec unlock_topic(id(), id()) :: {:ok, Topic.t()} | not_found() | not_allowed()
  def unlock_topic(topic_id, user_id), do: set_lock(:topic_unlocked, topic_id, user_id, nil)

  defp set_lock(type, topic_id, user_id, at) do
    change(type, fn ->
      with {:ok, user} <- fetch_user(user_id),
           {:ok, topic} <- fetch_topic(topic_id),
           :ok <- allow(user, :lock, topic),
           {:ok, topic} <- topic |> Changeset.change(locked_at: at) |> Repo.update() do
        {:ok, {user, topic}}
      end
    end)
  end

  @doc "Stops a member from writing. A reason is needed."
  @spec suspend_user(id(), id(), String.t() | nil) ::
          {:ok, User.t()} | invalid() | not_found() | not_allowed()
  def suspend_user(actor_id, user_id, reason) do
    change_user(:user_suspended, actor_id, user_id, :suspend, reason, fn user ->
      Changeset.change(user, suspended_at: DateTime.utc_now())
    end)
  end

  @spec restore_user(id(), id()) :: {:ok, User.t()} | not_found() | not_allowed()
  def restore_user(actor_id, user_id) do
    change_user(:user_restored, actor_id, user_id, :suspend, nil, fn user ->
      Changeset.change(user, suspended_at: nil)
    end)
  end

  @doc """
  Changes a member's role. Only an admin may do this.

  The first admin cannot be made by another one, so from `iex` you can pass
  `:system` as the actor.
  """
  @spec set_role(id() | :system, id(), atom() | String.t()) ::
          {:ok, User.t()} | invalid() | not_found() | not_allowed()
  def set_role(actor_id, user_id, role) do
    change_user(:role_changed, actor_id, user_id, :set_role, nil, &User.role(&1, role))
  end

  defp change_user(type, actor_id, user_id, action, reason, changeset) do
    change(type, reason, fn ->
      with {:ok, actor} <- fetch_actor(actor_id),
           {:ok, user} <- fetch_user(user_id),
           :ok <- allow(actor, action, user),
           {:ok, user} <- user |> changeset.() |> Repo.update() do
        {:ok, {if(actor != :system, do: actor), user}}
      end
    end)
  end

  defp fetch_actor(:system), do: {:ok, :system}
  defp fetch_actor(id), do: fetch_user(id)

  # The user was read a moment ago, in this transaction. A page may have an old copy,
  # from before a moderator lost their role.
  defp allow(user, action, record \\ nil)
  defp allow(:system, _action, _record), do: :ok

  defp allow(user, action, record) do
    if Policy.can?(user, action, record), do: :ok, else: {:error, :not_allowed}
  end

  @doc """
  Adds views to topics. `counts` maps the id of each topic to a number.

  Topics that do not exist are skipped. This is not an event: nobody did anything
  that another part of the forum should react to.
  """
  @spec add_views(%{id() => pos_integer()}) :: :ok
  def add_views(counts) do
    rows = for {id, views} <- counts, do: %{id: id, views: views}

    Repo.update_all(
      from(t in Topic,
        join: v in values(rows, %{id: :integer, views: :integer}),
        on: v.id == t.id,
        update: [inc: [view_count: v.views]]
      ),
      []
    )

    :ok
  end

  ## Reading

  @spec fetch_user(id()) :: {:ok, User.t()} | not_found()
  def fetch_user(id), do: fetch(User, :user, id)

  @spec fetch_forum(id()) :: {:ok, Forum.t()} | not_found()
  def fetch_forum(id), do: fetch(Forum, :forum, id)

  @spec fetch_topic(id()) :: {:ok, Topic.t()} | not_found()
  def fetch_topic(id), do: fetch(Topic, :topic, id)

  @doc "Finds a post. A deleted one is found, but has no text."
  @spec fetch_post(id()) :: {:ok, Post.t()} | not_found()
  def fetch_post(id) do
    with {:ok, post} <- fetch(Post, :post, id), do: {:ok, Post.redact(post)}
  end

  defp fetch(schema, kind, id) do
    case Repo.get(schema, id) do
      nil -> {:error, {:not_found, kind}}
      record -> {:ok, record}
    end
  end

  @doc "Lists forums, oldest first."
  @spec list_forums() :: [Forum.t()]
  def list_forums, do: Repo.all(from f in Forum, order_by: f.id)

  @doc "Lists a forum's topics with their authors, the most recently posted in first."
  @spec list_topics(id()) :: [Topic.t()]
  def list_topics(forum_id) do
    Repo.all(
      from t in Topic,
        where: t.forum_id == ^forum_id,
        order_by: [desc: t.last_post_id],
        preload: :user
    )
  end

  @doc "Lists a topic's posts with their authors, oldest first. Deleted ones have no text."
  @spec list_posts(id()) :: [Post.t()]
  def list_posts(topic_id) do
    from(p in Post, where: p.topic_id == ^topic_id, order_by: p.id, preload: :user)
    |> Repo.all()
    |> Enum.map(&Post.redact/1)
  end

  ## Saving and announcing

  # Every change goes through here. `fun` makes the change, and returns who did it
  # and what it happened to. The audit entry and the jobs are saved with it. Open
  # pages hear about it after the commit, because until then nobody else can see it.
  defp change(type, reason \\ nil, fun) do
    result =
      Repo.transact(fn ->
        with {:ok, {actor, record}} <- fun.(),
             event = event(type, actor, record, reason),
             {:ok, _entry} <- Audit.record(event) do
          Events.enqueue(event)
          {:ok, event}
        end
      end)

    with {:ok, event} <- result do
      Events.publish(:board, event)
      {:ok, event.record}
    end
  end

  defp event(type, actor, record, reason) do
    {forum_id, topic_id} = location(record)

    %Event{
      type: type,
      record: record,
      at: DateTime.utc_now(),
      actor_id: actor && actor.id,
      actor: actor,
      forum_id: forum_id,
      topic_id: topic_id,
      reason: reason
    }
  end

  defp location(%User{}), do: {nil, nil}
  defp location(%Forum{id: id}), do: {id, nil}
  defp location(%Topic{id: id, forum_id: forum_id}), do: {forum_id, id}
  defp location(%Post{topic: topic}), do: location(topic)
end
