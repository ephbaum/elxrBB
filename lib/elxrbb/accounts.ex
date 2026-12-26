defmodule ElxrBB.Accounts do
  @moduledoc """
  Who someone is, and how they prove it.

  Everyone can sign in with a link that is sent to their email address. Following the
  first one also creates the account. A password is an extra that members can add.
  """

  import Ecto.Query

  alias ElxrBB.Accounts.{Account, Link, Session, SignInEmail, Token}
  alias ElxrBB.{Board, Notifications, Repo}

  @link_minutes 15
  @session_days 14
  @recent_minutes 20

  def link_minutes, do: @link_minutes

  ## Links

  @doc """
  Sends a sign-in link to `attrs["email"]`.

  The answer is the same whether or not the address has an account, so nobody can use
  this to find out who is a member.
  """
  @spec request_link(map()) :: {:ok, String.t()} | {:error, Ecto.Changeset.t()}
  def request_link(attrs) do
    changeset = Account.email(%Account{}, attrs)

    with {:ok, %{email: email}} <- Ecto.Changeset.apply_action(changeset, :insert),
         {:ok, _job} <- Oban.insert(SignInEmail.new(%{email: email})) do
      {:ok, email}
    end
  end

  @doc "Saves a new link for `email` and returns its token."
  @spec create_link(String.t()) :: String.t()
  def create_link(email) do
    {token, hash} = Token.generate()
    Repo.insert!(%Link{email: email, token_hash: hash})
    token
  end

  @doc """
  Says whom a link is for, without using it up.

  Returns `{:member, email}`, or `{:new, email}` if the address has no account yet.
  """
  @spec check_link(String.t()) :: {:member | :new, String.t()} | :error
  def check_link(token) do
    case Repo.one(valid_link(token)) do
      nil -> :error
      %{email: email} -> {if(account_exists?(email), do: :member, else: :new), email}
    end
  end

  @doc """
  Creates the account for a link, together with the board user. `attrs` holds the
  `"username"`. The link stays valid, so that
  `sign_in_with_link/1` can use it next.
  """
  @spec register(String.t(), map()) ::
          {:ok, Board.User.t()} | {:error, Ecto.Changeset.t() | :invalid_link}
  def register(token, attrs) do
    case Repo.one(valid_link(token)) do
      nil ->
        {:error, :invalid_link}

      %{email: email} ->
        Board.create_user(attrs, fn user ->
          %Account{user_id: user.id} |> Account.email(%{email: email}) |> Repo.insert()
        end)
    end
  end

  @doc "Uses up a link and starts a session. Returns the token for the browser to keep."
  @spec sign_in_with_link(String.t()) :: {:ok, String.t()} | :error
  def sign_in_with_link(token) do
    # Deleting and reading in one step means that a link can only ever work once.
    with {1, [email]} <- Repo.delete_all(from l in valid_link(token), select: l.email),
         %Account{} = account <- Repo.get_by(Account, email: email) do
      {:ok, create_session(account)}
    else
      _ -> :error
    end
  end

  defp valid_link(token) do
    from l in Link,
      where: l.token_hash == ^Token.hash(token),
      where: l.inserted_at > ago(@link_minutes, "minute")
  end

  defp account_exists?(email), do: Repo.exists?(from a in Account, where: a.email == ^email)

  ## Passwords

  @doc "Starts a session for the owner of `email`, if `password` is right."
  @spec sign_in_with_password(String.t(), String.t()) :: {:ok, String.t()} | :error
  def sign_in_with_password(email, password) do
    account =
      if String.printable?(email), do: Repo.get_by(Account, email: Account.normalize(email))

    if account && account.password_hash do
      if Pbkdf2.verify_pass(password, account.password_hash),
        do: {:ok, create_session(account)},
        else: :error
    else
      # Take as long as with a real account, so that the time gives nothing away.
      Pbkdf2.no_user_verify()
      :error
    end
  end

  @doc """
  Sets a password, and signs the member out everywhere except in `session`.

  Links that were sent before stop working. Returns the sessions that ended. The member has to have signed in recently, so that
  nobody can do this at a computer that was left alone.
  """
  @spec set_password(Session.t(), map()) ::
          {:ok, [Session.t()]} | {:error, Ecto.Changeset.t() | :sign_in_again}
  def set_password(session, attrs) do
    if recent?(session) do
      Repo.transact(fn ->
        with {:ok, account} <- session.account |> Account.password(attrs) |> Repo.update() do
          others = from s in Session, where: s.account_id == ^account.id and s.id != ^session.id
          {_count, ended} = Repo.delete_all(from s in others, select: s)
          Repo.delete_all(from l in Link, where: l.email == ^account.email)
          {:ok, ended}
        end
      end)
    else
      {:error, :sign_in_again}
    end
  end

  @doc "Says whether the member signed in a short time ago."
  @spec recent?(Session.t()) :: boolean()
  def recent?(session) do
    DateTime.diff(DateTime.utc_now(), session.inserted_at, :minute) < @recent_minutes
  end

  ## Leaving

  @doc """
  Deletes a member's account, and everything that is only there because of it.

  Their posts stay, without their name. Returns the sessions that ended. As with a
  password, the member has to have signed in recently.
  """
  @spec delete_account(Session.t()) ::
          {:ok, [Session.t()]} | {:error, :sign_in_again | :not_allowed}
  def delete_account(%Session{account: account} = session) do
    if recent?(session) do
      sessions = Repo.all(from s in Session, where: s.account_id == ^account.id)

      with {:ok, _user} <- Board.leave(account.user_id, fn _user -> forget(account) end) do
        {:ok, sessions}
      end
    else
      {:error, :sign_in_again}
    end
  end

  # The database deletes the sessions together with the account.
  defp forget(account) do
    Repo.delete_all(from l in Link, where: l.email == ^account.email)
    Repo.delete_all(from j in sign_in_jobs(), where: j.args["email"] == ^account.email)
    Notifications.forget(account.user_id)
    Repo.delete_all(from a in Account, where: a.id == ^account.id)
    {:ok, nil}
  end

  defp sign_in_jobs, do: from(j in Oban.Job, where: j.worker == ^inspect(SignInEmail))

  ## Preferences

  @spec set_preferences(Account.t(), map()) ::
          {:ok, Account.t()} | {:error, Ecto.Changeset.t()}
  def set_preferences(account, attrs) do
    account |> Account.preferences(attrs) |> Repo.update()
  end

  @doc "Finds the address for emails about replies, unless the member turned them off."
  @spec reply_address(pos_integer()) :: {:ok, String.t()} | :none
  def reply_address(user_id) do
    case Repo.get_by(Account, user_id: user_id, email_replies: true) do
      nil -> :none
      account -> {:ok, account.email}
    end
  end

  ## Sessions

  defp create_session(account) do
    {token, hash} = Token.generate()
    Repo.insert!(%Session{account_id: account.id, token_hash: hash})
    token
  end

  @doc "Finds the session of a browser, with its account and board user."
  @spec fetch_session(String.t() | nil) :: {:ok, Session.t()} | :error
  def fetch_session(nil), do: :error

  def fetch_session(token) do
    query =
      from s in Session,
        where: s.token_hash == ^Token.hash(token),
        where: s.inserted_at > ago(@session_days, "day"),
        preload: [account: :user]

    case Repo.one(query) do
      nil -> :error
      session -> {:ok, session}
    end
  end

  @doc "Ends a session, and returns it if it existed."
  @spec sign_out(String.t()) :: Session.t() | nil
  def sign_out(token) do
    query = from s in Session, where: s.token_hash == ^Token.hash(token), select: s
    {_count, sessions} = Repo.delete_all(query)
    List.first(sessions)
  end

  @doc """
  Deletes links and sessions that are too old to use, and the addresses in the jobs
  that sent the links.
  """
  @spec delete_expired() :: :ok
  def delete_expired do
    Repo.delete_all(from l in Link, where: l.inserted_at <= ago(@link_minutes, "minute"))
    Repo.delete_all(from s in Session, where: s.inserted_at <= ago(@session_days, "day"))

    Repo.delete_all(
      from j in sign_in_jobs(),
        where: j.state in ["completed", "cancelled", "discarded"],
        where: j.inserted_at <= ago(1, "hour")
    )

    :ok
  end
end
