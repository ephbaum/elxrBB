defmodule ElxrBB.Board.PolicyTest do
  use ExUnit.Case, async: true

  alias ElxrBB.Board.{Policy, Post, Topic, User}

  @visitor nil
  @member %User{id: 1, role: :member}
  @moderator %User{id: 2, role: :moderator}
  @admin %User{id: 3, role: :admin}
  @everyone [@visitor, @member, @moderator, @admin]

  @other_member %User{id: 4, role: :member}
  @other_moderator %User{id: 5, role: :moderator}
  @other_admin %User{id: 6, role: :admin}

  # Each line: who may do it, the action and the record.
  test "who may do what" do
    for {allowed, action, record} <- [
          {[@member, @moderator, @admin], :start_topic, nil},
          {[@member, @moderator, @admin], :reply, %Topic{}},
          {[@moderator, @admin], :reply, %Topic{locked_at: ~U[2026-01-01 00:00:00Z]}},
          {[], :edit, %Post{user_id: 4}},
          {[@member], :edit, %Post{user_id: 1}},
          {[@moderator, @admin], :delete, %Post{user_id: 4}},
          {[@member, @moderator, @admin], :delete, %Post{user_id: 1}},
          {[@moderator, @admin], :lock, %Topic{}},
          {[@moderator, @admin], :read_audit_log, nil},
          {[@admin], :open_forum, nil},
          {[@moderator, @admin], :suspend, @other_member},
          {[@admin], :suspend, @other_moderator},
          {[], :suspend, @other_admin},
          {[], :suspend, @admin},
          {[@admin], :set_role, @other_admin},
          {[], :set_role, @admin},
          {[@member], :leave, @member},
          {[], :leave, @other_member},
          {[], :leave, @admin},
          {[], :set_role, %{@other_member | deleted_at: ~U[2026-01-01 00:00:00Z]}},
          {[], :something_new, nil}
        ] do
      may = Enum.filter(@everyone, &Policy.can?(&1, action, record))
      # With the action and the record in it, a failure shows which line is wrong.
      assert {action, record, may} == {action, record, allowed}
    end
  end

  test "someone who is suspended may do nothing, whatever their role" do
    suspended = %{@admin | suspended_at: DateTime.utc_now()}
    refute Policy.can?(suspended, :reply, %Topic{})
    refute Policy.can?(suspended, :edit, %Post{user_id: suspended.id})
    refute Policy.can?(suspended, :read_audit_log)
  end

  test "someone who is suspended may still leave, and then do nothing at all" do
    suspended = %{@member | suspended_at: DateTime.utc_now()}
    assert Policy.can?(suspended, :leave, suspended)

    gone = %{@member | deleted_at: DateTime.utc_now()}
    refute Policy.can?(gone, :leave, gone)
    refute Policy.can?(gone, :start_topic)
  end
end
