defmodule ElxrBB.Accounts.Token do
  @moduledoc """
  Secrets that prove who someone is, without a password.

  The person gets the token. The database keeps only its hash, so a stolen copy of
  the database signs nobody in.
  """

  @doc "Makes a token that nobody can guess, and returns it with its hash."
  @spec generate() :: {String.t(), binary()}
  def generate do
    token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    {token, hash(token)}
  end

  @spec hash(String.t()) :: binary()
  def hash(token), do: :crypto.hash(:sha256, token)
end
