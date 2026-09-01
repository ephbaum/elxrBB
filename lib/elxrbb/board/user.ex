defmodule ElxrBB.Board.User do
  @moduledoc """
  A board member.

  Authentication is deliberately not here. This record is the board's idea of a
  person -- who wrote a post, who is online, who can moderate -- and it stays
  usable whether credentials end up in Pow, in an OIDC provider, or nowhere at
  all because the deployment is behind an SSO proxy.
  """

  alias ElxrBB.Board.Schema

  @enforce_keys [:username]
  defstruct [
    :id,
    :username,
    :email,
    :bio,
    :inserted_at,
    role: :member
  ]

  @type role :: :member | :moderator | :admin
  @type t :: %__MODULE__{
          id: pos_integer() | nil,
          username: String.t(),
          email: String.t() | nil,
          bio: String.t() | nil,
          role: role(),
          inserted_at: DateTime.t() | nil
        }

  @roles [:member, :moderator, :admin]
  @username_format ~r/^[a-zA-Z0-9_-]+$/

  @doc "Returns the roles a user may hold, least privileged first."
  @spec roles() :: [role()]
  def roles, do: @roles

  @doc """
  Validates `attrs` and returns a user.

  Usernames are 3-32 characters of letters, digits, underscore and hyphen --
  narrow enough that a username is always safe in a URL and never ambiguous in
  an @-mention.
  """
  @spec new(map()) :: {:ok, t()} | {:error, Schema.errors()}
  def new(attrs) do
    Schema.build(__MODULE__, attrs, [:id, :username, :email, :bio, :role, :inserted_at], [
      &Schema.required(&1, [:username]),
      &Schema.length(&1, :username, 3, 32),
      &Schema.format(
        &1,
        :username,
        @username_format,
        "may only contain letters, digits, _ and -"
      ),
      &Schema.length(&1, :bio, 0, 2_000),
      &Schema.inclusion(&1, :role, @roles)
    ])
  end

  @doc "Returns whether `user` may moderate."
  @spec moderator?(t()) :: boolean()
  def moderator?(%__MODULE__{role: role}), do: role in [:moderator, :admin]
end
