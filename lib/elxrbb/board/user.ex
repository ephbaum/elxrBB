defmodule ElxrBB.Board.User do
  @moduledoc """
  A board member.

  This is the public identity: the name beside a post. Passwords and sessions
  belong to a different part of the system and never appear here.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import ElxrBB.Board.Validation

  @type t :: %__MODULE__{}

  schema "users" do
    field :username, :string
    field :bio, :string
    field :role, Ecto.Enum, values: [:member, :moderator, :admin], default: :member
    field :suspended_at, :utc_datetime_usec
    field :deleted_at, :utc_datetime_usec
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc """
  Checks `attrs` for a new user.

  `:role` is ignored if it is passed, so a sign-up form cannot create an admin.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :bio])
    |> clean_text([:username, :bio])
    |> validate_required([:username])
    |> validate_length(:username, min: 3, max: 32)
    |> validate_format(:username, ~r/\A[A-Za-z0-9_-]+\z/,
      message: "may only contain letters, digits, _ and -"
    )
    |> validate_length(:bio, max: 500)
    |> unique_constraint(:username)
  end

  @doc """
  Removes everything from a user that says who they were.

  Nobody can sign up with the new name, because it has spaces in it.
  """
  @spec leave(t()) :: Ecto.Changeset.t()
  def leave(user) do
    change(user,
      username: "deleted user #{user.id}",
      bio: nil,
      role: :member,
      deleted_at: DateTime.utc_now()
    )
  end

  @doc "Checks a new role. `ElxrBB.Board.set_role/3` checks who is asking."
  @spec role(t(), term()) :: Ecto.Changeset.t()
  def role(user, role), do: user |> cast(%{role: role}, [:role]) |> validate_required([:role])
end
