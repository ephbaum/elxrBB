defmodule ElxrBB.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  @type t :: %__MODULE__{}

  schema "users" do
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :confirmed_at, :utc_datetime
    field :authenticated_at, :utc_datetime, virtual: true

    field :username, :string
    field :bio, :string

    timestamps(type: :utc_datetime)
  end

  @username_format ~r/^[A-Za-z0-9_-]+$/
  @username_max_length ElxrBB.Accounts.Username.max_length()

  @doc """
  A user changeset for the public-facing profile: display name and biography.

  ## Options

    * `:validate_unique` - Set to false to skip the database round trip for the
      username, useful for live validation. Defaults to `true`.
  """
  def profile_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:username, :bio])
    |> validate_username(opts)
    |> validate_length(:bio, max: 500)
  end

  defp validate_username(changeset, opts) do
    changeset =
      changeset
      |> update_change(:username, &trim/1)
      |> validate_required([:username])
      |> validate_length(:username, min: 3, max: @username_max_length)
      |> validate_format(:username, @username_format,
        message: "may only contain letters, numbers, underscores and hyphens"
      )
      |> unique_constraint(:username, name: :users_lower_username_index)

    if Keyword.get(opts, :validate_unique, true) do
      validate_username_available(changeset)
    else
      changeset
    end
  end

  # The database enforces uniqueness case-insensitively via a functional index;
  # this check exists so the form can report the clash before the insert fails.
  defp validate_username_available(changeset) do
    with %{valid?: true} <- changeset,
         username when is_binary(username) <- get_change(changeset, :username),
         true <- username_taken?(username, get_field(changeset, :id)) do
      add_error(changeset, :username, "has already been taken")
    else
      _ -> changeset
    end
  end

  defp username_taken?(username, id) do
    from(u in __MODULE__, where: fragment("lower(?)", u.username) == ^String.downcase(username))
    |> then(fn query -> if id, do: from(u in query, where: u.id != ^id), else: query end)
    |> ElxrBB.Repo.exists?()
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email])
    |> validate_email(opts)
  end

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:email])
      |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
        message: "must have the @ sign and no spaces"
      )
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:email, ElxrBB.Repo)
      |> unique_constraint(:email)
      |> validate_email_changed()
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "did not change")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    # Examples of additional password validation:
    # |> validate_format(:password, ~r/[a-z]/, message: "at least one lower case character")
    # |> validate_format(:password, ~r/[A-Z]/, message: "at least one upper case character")
    # |> validate_format(:password, ~r/[!?@#$%^&*_0-9]/, message: "at least one digit or punctuation character")
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = DateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%ElxrBB.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end

  # `update_change/3` runs whenever the field is cast, including when it is
  # cast to nil, so trimming has to tolerate that and let `validate_required`
  # report the error.
  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)
end
