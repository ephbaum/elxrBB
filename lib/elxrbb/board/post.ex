defmodule ElxrBB.Board.Post do
  @moduledoc """
  One message in a topic.

  `:parent_id` is the post that this one answers, or `nil` if it answers the topic.
  A deleted post stays on the board with `:deleted_at` set, so that the replies to
  it still have a place.
  """

  alias ElxrBB.Board.Validation

  @enforce_keys [:body]
  defstruct [
    :id,
    :topic_id,
    :user_id,
    :parent_id,
    :body,
    :inserted_at,
    :edited_at,
    :deleted_at
  ]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          topic_id: pos_integer() | nil,
          user_id: pos_integer() | nil,
          parent_id: pos_integer() | nil,
          body: String.t() | nil,
          inserted_at: DateTime.t() | nil,
          edited_at: DateTime.t() | nil,
          deleted_at: DateTime.t() | nil
        }

  @doc "Validates `attrs` and builds a post."
  @spec new(map()) :: {:ok, t()} | {:error, Validation.errors()}
  def new(attrs) do
    with {:ok, attrs} <- validate(attrs, [:body, :parent_id]) do
      {:ok, struct!(__MODULE__, attrs)}
    end
  end

  @doc "Validates `attrs` and changes the body. Nothing else can be edited."
  @spec edit(t(), map()) :: {:ok, t()} | {:error, Validation.errors()}
  def edit(post, attrs) do
    with {:ok, attrs} <- validate(attrs, [:body]) do
      {:ok, %{post | body: attrs.body, edited_at: DateTime.utc_now()}}
    end
  end

  @doc "Marks the post as deleted. The text is kept, for moderators."
  @spec delete(t()) :: t()
  def delete(post), do: %{post | deleted_at: DateTime.utc_now()}

  @doc "Returns the post as readers may see it: a deleted one has no text."
  @spec redact(t()) :: t()
  def redact(%__MODULE__{deleted_at: nil} = post), do: post
  def redact(post), do: %{post | body: nil}

  defp validate(attrs, fields) do
    attrs = Validation.take(attrs, fields)

    errors =
      Validation.required(attrs, :body) ++
        Validation.length(attrs, :body, 1..20_000)

    Validation.check(errors, attrs)
  end
end
