defmodule ElxrBB.Accounts.Session do
  @moduledoc "One browser in which someone is signed in."

  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "sessions" do
    belongs_to :account, ElxrBB.Accounts.Account
    field :token_hash, :binary, redact: true
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
