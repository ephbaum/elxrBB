defmodule ElxrBB.ForumsFixtures do
  @moduledoc """
  Test helpers for creating entities via the `ElxrBB.Forums` context.
  """

  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]

  alias ElxrBB.Forums

  def unique_forum_name, do: "Forum #{System.unique_integer([:positive])}"

  @doc "Generates a forum."
  def forum_fixture(attrs \\ %{}) do
    {:ok, forum} =
      attrs
      |> Enum.into(%{
        name: unique_forum_name(),
        description: "some description"
      })
      |> Forums.create_forum()

    forum
  end

  @doc """
  Generates a topic. Pass `:forum` and/or `:user` to control its associations;
  both are created on demand otherwise.
  """
  def topic_fixture(attrs \\ %{}) do
    {forum, attrs} = Map.pop_lazy(Map.new(attrs), :forum, &forum_fixture/0)
    {user, attrs} = Map.pop_lazy(attrs, :user, &user_fixture/0)

    attrs = Enum.into(attrs, %{title: "some title", body: "some body"})

    {:ok, topic} = Forums.create_topic(forum, user, attrs)
    topic
  end

  @doc """
  Generates a reply. Pass `:topic` and/or `:user` to control its associations.
  """
  def reply_fixture(attrs \\ %{}) do
    {topic, attrs} = Map.pop_lazy(Map.new(attrs), :topic, &topic_fixture/0)
    {user, attrs} = Map.pop_lazy(attrs, :user, &user_fixture/0)

    attrs = Enum.into(attrs, %{body: "some reply"})

    {:ok, reply} = Forums.create_reply(topic, user, attrs)
    reply
  end
end
