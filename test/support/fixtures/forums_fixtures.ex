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
  Generates a reply. Pass `:topic`, `:user` and/or `:parent` to control its
  associations; passing `:parent` nests the reply and implies its topic.
  """
  def reply_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    {parent, attrs} = Map.pop(attrs, :parent)

    {topic, attrs} =
      case parent do
        nil -> Map.pop_lazy(attrs, :topic, &topic_fixture/0)
        %{topic_id: topic_id} -> {Forums.get_topic!(topic_id), Map.delete(attrs, :topic)}
      end

    {user, attrs} = Map.pop_lazy(attrs, :user, &user_fixture/0)

    attrs = Enum.into(attrs, %{body: "some reply"})

    {:ok, reply} = Forums.create_reply(topic, user, attrs, parent: parent)
    reply
  end

  @doc "Casts a vote and returns the updated post."
  def vote_fixture(post, user, value \\ 1) do
    {:ok, post} = Forums.vote(post, user, value)
    post
  end
end
