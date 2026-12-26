defmodule ElxrBB.Board.Event do
  @moduledoc """
  Something that happened on a board.

  The type is a fact in the past tense. `:record` is what it happened to, as a
  reader may see it, and `:actor` is the user who did it. `:forum_id` and
  `:topic_id` say where it happened, if it happened in one. `:reason` is what a
  moderator gave as the reason, and is not for everyone to see.
  """

  alias ElxrBB.Board

  @enforce_keys [:type, :record, :at]
  defstruct [:type, :record, :at, :actor, :actor_id, :forum_id, :topic_id, :reason]

  @type type ::
          :user_joined
          | :user_left
          | :forum_created
          | :topic_started
          | :reply_posted
          | :post_edited
          | :post_deleted
          | :topic_locked
          | :topic_unlocked
          | :user_suspended
          | :user_restored
          | :role_changed

  @type t :: %__MODULE__{
          type: type(),
          record: Board.board_record(),
          at: DateTime.t(),
          actor: Board.User.t() | nil,
          actor_id: Board.id() | nil,
          forum_id: Board.id() | nil,
          topic_id: Board.id() | nil,
          reason: String.t() | nil
        }
end
