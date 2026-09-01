defmodule ElxrBB.Board.Post do
  @moduledoc """
  A single message in a topic.

  `:parent_id` carries threaded replies -- a post that answers another post
  rather than the topic. It is `nil` for a flat reply, which is how phpBB
  behaves and how most posts are written.

  Deletion is soft: a moderator removing a post sets `:deleted_at` so the
  thread keeps its shape and the audit trail survives. Rendering decides
  whether to show a tombstone or hide the row entirely.
  """

  alias ElxrBB.Board.Schema

  @enforce_keys [:topic_id, :user_id, :body]
  defstruct [
    :id,
    :topic_id,
    :user_id,
    :body,
    :parent_id,
    :inserted_at,
    :edited_at,
    :deleted_at
  ]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          topic_id: pos_integer(),
          user_id: pos_integer(),
          body: String.t(),
          parent_id: pos_integer() | nil,
          inserted_at: DateTime.t() | nil,
          edited_at: DateTime.t() | nil,
          deleted_at: DateTime.t() | nil
        }

  @max_body 40_000

  @doc "Validates `attrs` and returns a post."
  @spec new(map()) :: {:ok, t()} | {:error, Schema.errors()}
  def new(attrs) do
    Schema.build(
      __MODULE__,
      attrs,
      [:id, :topic_id, :user_id, :body, :parent_id, :inserted_at, :edited_at, :deleted_at],
      [
        &Schema.required(&1, [:topic_id, :user_id, :body]),
        &Schema.length(&1, :body, 1, @max_body)
      ]
    )
  end

  @doc "Returns whether `post` has been soft-deleted."
  @spec deleted?(t()) :: boolean()
  def deleted?(%__MODULE__{deleted_at: nil}), do: false
  def deleted?(%__MODULE__{}), do: true
end
