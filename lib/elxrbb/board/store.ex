defmodule ElxrBB.Board.Store do
  @moduledoc """
  The persistence boundary for the board.

  `ElxrBB.Board` never touches a table or a query. It talks to this behaviour,
  which keeps two things true at once: the domain is testable in microseconds
  against `ElxrBB.Board.Store.ETS`, and swapping in a Postgres-backed store
  later is an additive change rather than a rewrite of every context function.

  That boundary is the thing the first attempt at this project did not have.
  Generated LiveViews called generated contexts which called `Repo` directly,
  so there was no seam to test at, no seam to cache at, and no way to reason
  about the application without a database running.

  ## Kinds

  Records are addressed by a `kind` atom -- `:user`, `:forum`, `:topic`,
  `:post` -- so a store implements four callbacks rather than sixteen.
  """

  alias ElxrBB.Board.{Forum, Post, Topic, User}

  @type kind :: :user | :forum | :topic | :post
  @type entity :: User.t() | Forum.t() | Topic.t() | Post.t()
  @type id :: pos_integer()

  @doc "Returns the next unused id for `kind`."
  @callback next_id(kind()) :: id()

  @doc """
  Stores `entity`, assigning an id if it does not have one.

  Returns `{:error, {:taken, field}}` when a uniqueness rule would be broken.
  """
  @callback insert(kind(), entity()) :: {:ok, entity()} | {:error, {:taken, atom()}}

  @doc """
  Applies `fun` to the stored record, serialised against other writers.

  The read-modify-write happens inside the store so two concurrent replies to
  the same topic cannot both read the old `last_post_at` and race each other.
  """
  @callback update(kind(), id(), (entity() -> entity())) ::
              {:ok, entity()} | {:error, :not_found}

  @doc "Fetches a record by id."
  @callback fetch(kind(), id()) :: {:ok, entity()} | :error

  @doc "Fetches a record by the value of one field, e.g. `:username` or `:slug`."
  @callback fetch_by(kind(), atom(), term()) :: {:ok, entity()} | :error

  @doc "Returns all forums, ordered by `:position` then `:id`."
  @callback list_forums() :: [Forum.t()]

  @doc """
  Returns a page of topics in `forum_id`: pinned first, then most recently
  posted in.

  Options: `:limit`, `:offset`.
  """
  @callback list_topics(id(), keyword()) :: [Topic.t()]

  @doc """
  Returns a page of posts in `topic_id`, oldest first.

  Options: `:limit`, `:offset`, `:include_deleted` (default `false`).
  """
  @callback list_posts(id(), keyword()) :: [Post.t()]

  @doc "Counts topics in a forum."
  @callback count_topics(id()) :: non_neg_integer()

  @doc "Counts non-deleted posts in a topic."
  @callback count_posts(id()) :: non_neg_integer()

  @doc "Removes everything. Test support; production stores may raise."
  @callback reset() :: :ok

  @doc """
  The configured store module.

      config :elxrbb, store: ElxrBB.Board.Store.ETS
  """
  @spec impl() :: module()
  def impl, do: Application.get_env(:elxrbb, :store, ElxrBB.Board.Store.ETS)
end
