defmodule ElxrBB.Notifications.Notification do
  @moduledoc "Tells one user about one post."

  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "notifications" do
    belongs_to :user, ElxrBB.Board.User
    belongs_to :post, ElxrBB.Board.Post
    field :read_at, :utc_datetime_usec
    field :emailed_at, :utc_datetime_usec
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
