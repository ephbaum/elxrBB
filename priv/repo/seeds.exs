# Development seeds: a handful of forums so a fresh checkout has something to
# look at. Run with `mix run priv/repo/seeds.exs` (or via `mix setup`).
#
# Idempotent — re-running it leaves the existing forums alone.

alias ElxrBB.Forums

forums = [
  %{
    name: "Announcements",
    description: "News about elxrBB itself: releases, downtime, and roadmap."
  },
  %{
    name: "Elixir",
    description: "The language: processes, OTP, pattern matching, and the odd macro."
  },
  %{
    name: "Phoenix",
    description: "The framework: LiveView, Ecto, channels, and deployment."
  },
  %{
    name: "Introductions",
    description: "New here? Say hello and tell us what you are building."
  },
  %{
    name: "Off Topic",
    description: "Everything else."
  }
]

existing = MapSet.new(Forums.list_forums(), &String.downcase(&1.name))

for attrs <- forums, not MapSet.member?(existing, String.downcase(attrs.name)) do
  {:ok, forum} = Forums.create_forum(attrs)
  IO.puts("created forum #{forum.name}")
end
