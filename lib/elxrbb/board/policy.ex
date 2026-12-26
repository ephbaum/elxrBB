defmodule ElxrBB.Board.Policy do
  @moduledoc """
  Who may do what. These rules are the only place that decides it.

  The board asks before every change, and pages ask to know which buttons to show.
  """

  alias ElxrBB.Board.{Post, Topic, User}

  @type action ::
          :start_topic
          | :reply
          | :edit
          | :delete
          | :lock
          | :open_forum
          | :suspend
          | :set_role
          | :leave
          | :read_audit_log

  @doc """
  Says whether `user` may do `action` to `record`. A visitor is `nil`.

  Whatever no rule allows is forbidden.
  """
  @spec can?(User.t() | nil, action(), term()) :: boolean()
  def can?(user, action, record \\ nil)

  def can?(nil, _action, _record), do: false
  def can?(%User{deleted_at: at}, _action, _record) when at != nil, do: false
  def can?(_user, _action, %User{deleted_at: at}) when at != nil, do: false

  # Suspended members may leave too. An admin first has to find someone who takes over.
  def can?(user, :leave, %User{} = other), do: user.id == other.id and user.role != :admin
  def can?(%User{suspended_at: at}, _action, _record) when at != nil, do: false

  def can?(_user, :start_topic, _forum), do: true
  def can?(user, :reply, %Topic{locked_at: at}), do: at == nil or staff?(user)

  # A moderator can remove words, but never put them in someone's mouth.
  def can?(user, :edit, %Post{} = post), do: post.user_id == user.id
  def can?(user, :delete, %Post{} = post), do: post.user_id == user.id or staff?(user)

  def can?(user, :lock, %Topic{}), do: staff?(user)
  def can?(user, :read_audit_log, _record), do: staff?(user)
  def can?(user, :open_forum, _record), do: user.role == :admin

  # This also means that nobody can do it to themselves.
  def can?(user, :suspend, %User{} = other), do: rank(user) > rank(other)
  def can?(user, :set_role, %User{} = other), do: user.role == :admin and user.id != other.id

  def can?(_user, _action, _record), do: false

  @doc "Says whether a user is a moderator or an admin."
  @spec staff?(User.t()) :: boolean()
  def staff?(user), do: rank(user) > 0

  defp rank(%User{role: :member}), do: 0
  defp rank(%User{role: :moderator}), do: 1
  defp rank(%User{role: :admin}), do: 2
end
