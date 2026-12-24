defmodule ElxrBB.Board.User do
  @moduledoc """
  A board member.

  This is the public identity: the name beside a post. Passwords and sessions
  belong to a different part of the system and never appear here.
  """

  alias ElxrBB.Board.Validation

  @enforce_keys [:username]
  defstruct [:id, :username, :bio, :inserted_at, role: :member]

  @type role :: :member | :moderator | :admin
  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          username: String.t(),
          bio: String.t() | nil,
          inserted_at: DateTime.t() | nil,
          role: role()
        }

  @doc """
  Validates `attrs` and builds a user.

  `:role` is ignored if it is passed, so a sign-up form cannot create an admin.
  """
  @spec new(map()) :: {:ok, t()} | {:error, Validation.errors()}
  def new(attrs) do
    attrs = Validation.take(attrs, [:username, :bio])

    errors =
      Validation.required(attrs, :username) ++
        Validation.length(attrs, :username, 3..32) ++
        Validation.format(
          attrs,
          :username,
          ~r/\A[A-Za-z0-9_-]+\z/,
          "may only contain letters, digits, _ and -"
        ) ++
        Validation.length(attrs, :bio, 1..500)

    with {:ok, attrs} <- Validation.check(errors, attrs) do
      {:ok, struct!(__MODULE__, attrs)}
    end
  end
end
