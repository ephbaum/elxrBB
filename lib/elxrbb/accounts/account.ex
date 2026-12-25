defmodule ElxrBB.Accounts.Account do
  @moduledoc """
  The private side of a member: how they sign in.

  The public side is the `ElxrBB.Board.User` that belongs to it. Nothing in here is
  ever shown to anyone else.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "accounts" do
    belongs_to :user, ElxrBB.Board.User
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :password_hash, :string, redact: true
    field :email_replies, :boolean, default: true
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc """
  Checks an email address.

  Only an email that arrives can prove that an address is right, so this looks for
  obvious mistakes and nothing more.
  """
  @spec email(t(), map()) :: Ecto.Changeset.t()
  def email(account, attrs) do
    account
    |> cast(attrs, [:email])
    |> update_change(:email, &normalize/1)
    |> validate_required([:email])
    |> validate_length(:email, max: 160)
    |> validate_format(:email, ~r/\A[!-?A-~]+@[!-?A-~]+\z/, message: "must be an email address")
    |> unique_constraint(:email)
  end

  @doc "Checks a new password, and replaces it with its hash."
  @spec password(t(), map()) :: Ecto.Changeset.t()
  def password(account, attrs) do
    account
    |> cast(attrs, [:password])
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 200)
    |> hash_password()
  end

  @doc "Checks a change to what the member wants to be told."
  @spec preferences(t(), map()) :: Ecto.Changeset.t()
  def preferences(account, attrs) do
    account |> cast(attrs, [:email_replies]) |> validate_required([:email_replies])
  end

  @doc "Returns an address in the form that the database keeps."
  @spec normalize(String.t() | nil) :: String.t() | nil
  def normalize(nil), do: nil
  def normalize(email), do: email |> String.trim() |> String.downcase()

  defp hash_password(%{valid?: true, changes: %{password: password}} = changeset) do
    changeset
    |> put_change(:password_hash, Pbkdf2.hash_pwd_salt(password))
    |> delete_change(:password)
  end

  defp hash_password(changeset), do: changeset
end
