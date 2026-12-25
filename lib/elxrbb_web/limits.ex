defmodule ElxrBBWeb.Limits do
  @moduledoc """
  How often visitors may do the things that can be abused.

  The limits for an address on the internet are higher, because a whole school or
  office can share one.
  """

  alias ElxrBB.Accounts.Account
  alias ElxrBB.Board.{Policy, User}
  alias ElxrBB.RateLimit

  @quarter 15 * 60

  @doc "Before a sign-in link is sent."
  @spec link(term(), term()) :: :ok | :error
  def link(ip, email), do: both({:link, ip}, 30, {:link, name(email)}, 3)

  @doc "Before a password is checked."
  @spec password(term(), term()) :: :ok | :error
  def password(ip, email), do: both({:password, ip}, 30, {:password, name(email)}, 5)

  @doc "Before a member writes something. Moderators may have a lot to clean up."
  @spec write(User.t()) :: :ok | :error
  def write(user) do
    if Policy.staff?(user), do: :ok, else: RateLimit.hit({:write, user.id}, 10, 60)
  end

  @doc "Before a search. It is more work for the database than any other page."
  @spec search(term()) :: :ok | :error
  def search(ip), do: RateLimit.hit({:search, ip}, 60, 60)

  defp both(key1, limit1, key2, limit2) do
    with :ok <- RateLimit.hit(key1, limit1, @quarter), do: RateLimit.hit(key2, limit2, @quarter)
  end

  # Different spellings of an address count as one. The hash is short, however long the
  # text was, so nobody can fill the memory with it.
  defp name(email) when is_binary(email),
    do: :crypto.hash(:sha256, Account.normalize(email))

  defp name(_email), do: nil
end
