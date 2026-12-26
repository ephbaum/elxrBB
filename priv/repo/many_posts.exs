# Fills the development database, to see how the forum behaves when it is large:
# 10,000 topics with 20 posts each, and one topic with 20,000 posts.
#
#     mix run priv/repo/many_posts.exs
#
import Ecto.Query

alias ElxrBB.{Board, Repo}

now = System.os_time(:second)
{:ok, user} = Board.create_user(%{username: "robot#{now}"})
{:ok, forum} = Board.create_forum(%{name: "Large #{now}"})

Repo.transact(
  fn ->
    Repo.query!(
      """
      INSERT INTO topics (forum_id, user_id, title, slug, inserted_at)
      SELECT $1, $2, 'Generated topic ' || n, 'generated-topic-' || n, now()
      FROM generate_series(0, 10000) n
      """,
      [forum.id, user.id]
    )

    Repo.query!(
      """
      INSERT INTO posts (topic_id, user_id, body, inserted_at)
      SELECT t.id, $2, 'Post ' || n || ' about ' ||
             (ARRAY['processes', 'supervisors', 'messages', 'timers'])[1 + n % 4] ||
             ' and the number ' || md5(t.id || '-' || n), now()
      FROM topics t,
           generate_series(1, CASE WHEN t.slug = 'generated-topic-0' THEN 20000 ELSE 20 END) n
      WHERE t.forum_id = $1
      """,
      [forum.id, user.id]
    )

    Repo.query!(
      """
      UPDATE topics t SET last_post_id = p.last, post_count = p.count
      FROM (SELECT topic_id, max(id) AS last, count(*) AS count FROM posts GROUP BY topic_id) p
      WHERE p.topic_id = t.id AND t.forum_id = $1
      """,
      [forum.id]
    )

    {:ok, forum}
  end,
  timeout: :infinity
)

Repo.query!("ANALYZE", [], timeout: :infinity)

id = Repo.one!(from t in Board.Topic, where: t.forum_id == ^forum.id, select: min(t.id))
IO.puts("The large topic is at http://localhost:4000/topics/#{id}")
