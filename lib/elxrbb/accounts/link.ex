defmodule ElxrBB.Accounts.Link do
  @moduledoc "A sign-in link that was sent to an email address, and not used yet."

  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "links" do
    field :email, :string
    field :token_hash, :binary, redact: true
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
