defmodule ElxrBB.Notifications do
  @moduledoc """
  Tells members that somebody answered them.

  The board knows nothing about this. `ElxrBB.Events` starts a job for each reply, and
  the job calls `notify/1`.
  """

  import Ecto.Query

  alias ElxrBB.Board.Post
  alias ElxrBB.Notifications.{EmailWorker, Notification}
  alias ElxrBB.{PubSub, Repo}

  @doc """
  Notifies the author of the topic, and of the post that this one answers.

  It is safe to call this twice for the same post. The second time does nothing.
  """
  @spec notify(pos_integer()) :: :ok | {:error, term()}
  def notify(post_id) do
    post =
      Repo.one(from p in visible_posts(), where: p.id == ^post_id, preload: [:topic, :parent])

    # The post may have been deleted before the job ran.
    if post, do: save(post, recipients(post)), else: :ok
  end

  defp recipients(post) do
    [post.topic.user_id, post.parent && post.parent.user_id]
    |> Enum.uniq()
    |> Enum.reject(&(&1 in [nil, post.user_id]))
  end

  defp save(post, user_ids) do
    now = DateTime.utc_now()
    rows = for id <- user_ids, do: %{user_id: id, post_id: post.id, inserted_at: now}

    result =
      Repo.transact(fn ->
        # Only the rows that are new come back.
        {_count, new} =
          Repo.insert_all(Notification, rows,
            on_conflict: :nothing,
            conflict_target: [:user_id, :post_id],
            returning: [:user_id]
          )

        Enum.each(new, &Oban.insert!(EmailWorker.later(&1.user_id)))
        {:ok, new}
      end)

    with {:ok, new} <- result, do: Enum.each(new, &tell(&1.user_id))
  end

  ## Reading

  @doc "Lists the latest notifications of a user, newest first."
  @spec list(pos_integer()) :: [Notification.t()]
  def list(user_id) do
    Repo.all(
      from n in for_user(user_id),
        order_by: [desc: n.id],
        limit: 50,
        preload: [post: [:user, :topic]]
    )
  end

  @spec count_unread(pos_integer()) :: non_neg_integer()
  def count_unread(user_id), do: user_id |> unread() |> Repo.aggregate(:count)

  @doc "Marks everything as read, or only what is about the topic `:topic_id`."
  @spec mark_read(pos_integer(), topic_id: pos_integer()) :: :ok
  def mark_read(user_id, filters \\ []) do
    query =
      case filters[:topic_id] do
        nil -> unread(user_id)
        id -> from [post: p] in unread(user_id), where: p.topic_id == ^id
      end

    {count, _} = Repo.update_all(query, set: [read_at: DateTime.utc_now()])
    if count > 0, do: tell(user_id), else: :ok
  end

  @doc "Deletes all notifications of a user."
  @spec forget(pos_integer()) :: :ok
  def forget(user_id) do
    Repo.delete_all(from n in Notification, where: n.user_id == ^user_id)
    :ok
  end

  ## Email

  @doc "Lists what a user has neither seen nor been sent, oldest first."
  @spec list_to_email(pos_integer()) :: [Notification.t()]
  def list_to_email(user_id) do
    Repo.all(
      from n in unread(user_id),
        where: is_nil(n.emailed_at),
        order_by: n.id,
        preload: [post: [:user, :topic]]
    )
  end

  @spec mark_emailed([Notification.t()]) :: :ok
  def mark_emailed(notifications) do
    ids = Enum.map(notifications, & &1.id)
    now = DateTime.utc_now()
    Repo.update_all(from(n in Notification, where: n.id in ^ids), set: [emailed_at: now])
    :ok
  end

  ## Queries

  defp unread(user_id), do: from(n in for_user(user_id), where: is_nil(n.read_at))

  # Nobody should be sent to a post that is gone.
  defp for_user(user_id) do
    from n in Notification,
      join: p in ^visible_posts(),
      on: p.id == n.post_id,
      as: :post,
      where: n.user_id == ^user_id
  end

  defp visible_posts, do: from(p in Post, where: is_nil(p.deleted_at))

  ## Open pages

  @doc """
  Subscribes the calling process to changes for one user.

  It receives `:notifications_changed`, and can then count or list them again.
  """
  @spec subscribe(pos_integer()) :: :ok | {:error, term()}
  def subscribe(user_id), do: Phoenix.PubSub.subscribe(PubSub, channel(user_id))

  defp tell(user_id) do
    Phoenix.PubSub.broadcast(PubSub, channel(user_id), :notifications_changed)
  end

  defp channel(user_id), do: "notifications:#{user_id}"
end
