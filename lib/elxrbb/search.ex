defmodule ElxrBB.Search do
  @moduledoc """
  Finds topics by their title, and posts by their text.

  PostgreSQL does the work. It compares words and not letters, so "process" also finds
  "processes". People can put a phrase in quotes, and leave out a word with a minus.
  """

  import Ecto.Query

  alias ElxrBB.Board.{Post, Topic}
  alias ElxrBB.Repo

  @posts_per_page 20
  @max_topics 5
  @max_length 200

  # These stand around the words that were found. People do not type them.
  @start "\x02"
  @stop "\x03"
  @headline "StartSel=#{@start}, StopSel=#{@stop}, MaxWords=30, MinWords=10"

  @type excerpt :: [{:match | :text, String.t()}]

  @doc "Makes what a visitor typed safe to search for."
  @spec clean(term()) :: String.t()
  def clean(query) when is_binary(query) do
    if String.valid?(query),
      do: query |> String.replace(<<0>>, "") |> String.trim() |> String.slice(0, @max_length),
      else: ""
  end

  def clean(_query), do: ""

  @doc "Finds the topics whose titles fit best."
  @spec topics(String.t()) :: [Topic.t()]
  def topics(query) do
    query = clean(query)

    Repo.all(
      from t in Topic,
        where: fragment("? @@ websearch_to_tsquery('english', ?)", t.search, ^query),
        order_by: [desc: t.last_post_id],
        limit: @max_topics
    )
  end

  @doc """
  Finds a page of posts, newest first, each with the part of the text that matches.

  For the next page, pass the id of the last post as `:before`.
  """
  @spec posts(String.t(), before: pos_integer() | nil) :: [{Post.t(), excerpt()}]
  def posts(query, opts \\ []) do
    query = clean(query)

    from(p in Post,
      where: is_nil(p.deleted_at),
      where: fragment("? @@ websearch_to_tsquery('english', ?)", p.search, ^query),
      order_by: [desc: p.id],
      limit: @posts_per_page,
      preload: [:user, :topic],
      select:
        {p,
         fragment(
           "ts_headline('english', ?, websearch_to_tsquery('english', ?), ?)",
           p.body,
           ^query,
           ^@headline
         )}
    )
    |> before(opts[:before])
    |> Repo.all()
    |> Enum.map(fn {post, headline} -> {post, excerpt(headline)} end)
  end

  defp before(query, nil), do: query
  defp before(query, id), do: where(query, [p], p.id < ^id)

  @doc "Says whether a page is full, so that there may be another one."
  @spec full?([{Post.t(), excerpt()}]) :: boolean()
  def full?(posts), do: length(posts) == @posts_per_page

  # The text comes from members, so it must not become HTML. This takes the marks out,
  # and the page decides what a match looks like.
  defp excerpt(headline) do
    [text | matches] = String.split(headline, @start)

    [{:text, text} | Enum.flat_map(matches, &split_match/1)]
    |> Enum.reject(fn {_kind, text} -> text == "" end)
  end

  defp split_match(part) do
    case String.split(part, @stop, parts: 2) do
      [match, text] -> [{:match, match}, {:text, text}]
      [text] -> [{:text, text}]
    end
  end
end
