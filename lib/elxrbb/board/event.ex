defmodule ElxrBB.Board.Event do
  @moduledoc """
  Something that happened on a board.

  The type is a fact in the past tense. `:record` is what it happened to, as a
  reader may see it, and `:actor` is the user who did it. `:forum_id` and
  `:topic_id` say where it happened, if it happened in one.
  """

  alias ElxrBB.Board

  @enforce_keys [:type, :record, :at]
  defstruct [:type, :record, :at, :actor, :actor_id, :forum_id, :topic_id]

  @type type ::
          :user_joined
          | :forum_created
          | :topic_started
          | :reply_posted
          | :post_edited
          | :post_deleted

  @type t :: %__MODULE__{
          type: type(),
          record: Board.board_record(),
          at: DateTime.t(),
          actor: Board.User.t() | nil,
          actor_id: Board.id() | nil,
          forum_id: Board.id() | nil,
          topic_id: Board.id() | nil
        }
end
