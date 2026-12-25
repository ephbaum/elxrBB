defmodule ElxrBB.Board do
  @moduledoc """
  The bulletin board: every change that can be made to it, and every way to read it.

  A change runs in a database transaction, together with the jobs that it leads to.
  When it has been saved, `ElxrBB.Events` announces it.
  """

  import Ecto.Query

  alias Ecto.Changeset
  alias ElxrBB.Board.{Event, Forum, Post, Topic, User}
  alias ElxrBB.{Events, Repo}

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

  @doc "Adds a forum. Names that produce the same slug count as the same name."
  @spec create_forum(map()) :: {:ok, Forum.t()} | invalid()
  def create_forum(attrs) do
    change(:forum_created, fn ->
      with {:ok, forum} <- %Forum{} |> Forum.changeset(attrs) |> Repo.insert() do
        {:ok, {nil, forum}}
      end
    end)
  end

  @doc """
  Starts a topic. `attrs` holds the `:title` and the `:body` of the opening post.

  A topic without a post never exists: both are saved, or neither is.
  """
  @spec create_topic(id(), id(), map()) :: {:ok, Topic.t()} | invalid() | not_found()
  def create_topic(forum_id, user_id, attrs) do
    change(:topic_started, fn ->
      with {:ok, _forum} <- fetch_forum(forum_id),
           {:ok, user} <- fetch_user(user_id),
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
  @spec create_post(id(), id(), map()) :: {:ok, Post.t()} | invalid() | not_found()
  def create_post(topic_id, user_id, attrs) do
    change(:reply_posted, fn ->
      with {:ok, topic} <- fetch_topic(topic_id),
           {:ok, user} <- fetch_user(user_id),
           {:ok, post} <- insert_post(topic, user, attrs) do
        {:ok, {user, post}}
      end
    end)
  end

  # The post and the numbers on its topic change together, or not at all. Two replies
  # may finish in either order, so the topic keeps the higher id.
  defp insert_post(topic, user, attrs) do
    changeset =
      %Post{topic_id: topic.id, user_id: user.id}
      |> Post.changeset(attrs)
      |> validate_parent(topic.id)

    with {:ok, post} <- Repo.insert(changeset) do
      Repo.update_all(
        from(t in Topic,
          where: t.id == ^topic.id,
          update: [
            inc: [post_count: 1],
            set: [last_post_id: fragment("GREATEST(?, ?)", t.last_post_id, ^post.id)]
          ]
        ),
        []
      )

      {:ok, %{post | topic: topic, user: user}}
    end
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
      with {:ok, post} <- lock_own_post(post_id, user_id),
           {:ok, post} <- post |> Post.edit(attrs) |> Repo.update() do
        {:ok, {post.user, post}}
      end
    end)
  end

  @doc "Deletes a post, leaving its place in the topic. Only its author may do this."
  @spec delete_post(id(), id()) :: {:ok, Post.t()} | not_found() | not_allowed()
  def delete_post(post_id, user_id) do
    change(:post_deleted, fn ->
      with {:ok, post} <- lock_own_post(post_id, user_id),
           {:ok, post} <- post |> Post.delete() |> Repo.update() do
        Repo.update_all(from(t in Topic, where: t.id == ^post.topic_id), inc: [post_count: -1])
        {:ok, {post.user, Post.redact(post)}}
      end
    end)
  end

  # Nobody else can change the post until this transaction ends. Without the lock,
  # two requests to delete it could both succeed and count it twice.
  defp lock_own_post(post_id, user_id) do
    query = from p in Post, where: p.id == ^post_id and is_nil(p.deleted_at), lock: "FOR UPDATE"

    case Repo.one(query) do
      %Post{user_id: ^user_id} = post -> {:ok, Repo.preload(post, [:user, :topic])}
      %Post{} -> {:error, :not_allowed}
      nil -> {:error, {:not_found, :post}}
    end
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
  # and what it happened to. The jobs are saved with it. Open pages hear about it
  # after the commit, because until then nobody else can see it.
  defp change(type, fun) do
    result =
      Repo.transact(fn ->
        with {:ok, {actor, record}} <- fun.() do
          event = event(type, actor, record)
          Events.enqueue(event)
          {:ok, event}
        end
      end)

    with {:ok, event} <- result do
      Events.publish(:board, event)
      {:ok, event.record}
    end
  end

  defp event(type, actor, record) do
    {forum_id, topic_id} = location(record)

    %Event{
      type: type,
      record: record,
      at: DateTime.utc_now(),
      actor_id: actor && actor.id,
      actor: actor,
      forum_id: forum_id,
      topic_id: topic_id
    }
  end

  defp location(%User{}), do: {nil, nil}
  defp location(%Forum{id: id}), do: {id, nil}
  defp location(%Topic{id: id, forum_id: forum_id}), do: {forum_id, id}
  defp location(%Post{topic: topic}), do: location(topic)
end
