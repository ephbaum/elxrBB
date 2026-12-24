defmodule ElxrBB.Board.Post do
  @moduledoc """
  One message in a topic.
  """

  alias ElxrBB.Board.Validation

  @enforce_keys [:body]
  defstruct [:id, :topic_id, :user_id, :body, :inserted_at]

  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          topic_id: pos_integer() | nil,
          user_id: pos_integer() | nil,
          body: String.t(),
          inserted_at: DateTime.t() | nil
        }

  @doc "Validates `attrs` and builds a post."
  @spec new(map()) :: {:ok, t()} | {:error, Validation.errors()}
  def new(attrs) do
    attrs = Validation.take(attrs, [:body])

    errors =
      Validation.required(attrs, :body) ++
        Validation.length(attrs, :body, 1..20_000)

    with {:ok, attrs} <- Validation.check(errors, attrs) do
      {:ok, struct!(__MODULE__, attrs)}
    end
  end
end
