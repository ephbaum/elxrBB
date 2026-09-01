# elxrBB

A bulletin board — the phpBB shape: forums, topics, threaded replies, who's
online — built on OTP rather than on a request/response framework with a
database behind it.

```
$ mix test --include distributed
1 doctest, 118 tests, 0 failures
```

Built and tested on **Elixir 1.20.4 / Erlang/OTP 28.5.0.5** (see
`.tool-versions`). `mix.exs` requires what has actually been run, not a wider
range nobody has tried.

## Status

**The core domain and runtime are built and tested. There is no web layer yet.**

| Layer | State |
|---|---|
| `ElxrBB.Board` — users, forums, topics, posts | done, tested |
| `ElxrBB.PubSub` — cluster-wide events over `:pg` | done, tested across real nodes |
| `ElxrBB.Presence` — who's online, cluster-wide | done, tested across real nodes |
| `ElxrBB.Counters` — write-hot counts kept out of the database | done, tested under concurrency |
| `ElxrBB.Board.Store.ETS` — in-memory store | done, tested |
| `ElxrBB.Board.Store.Postgres` | not started |
| Phoenix + LiveView web layer | not started |

The core has **no dependencies**. Everything above is OTP: `:pg`, `:ets`,
`GenServer`, `Supervisor`, process monitors. That is not asceticism — see
[ARCHITECTURE.md](ARCHITECTURE.md) — but it does mean `mix test` runs with
nothing installed and nothing running.

## Try it

```console
$ mix test                       # the domain, presence, counters, pubsub
$ mix test --include distributed # the above, plus real multi-node tests
$ iex -S mix
```

```elixir
{:ok, forum} = ElxrBB.Board.create_forum(%{name: "Elixir & OTP"})
{:ok, ada}   = ElxrBB.Board.create_user(%{username: "ada"})

ElxrBB.Board.subscribe_to_forum(forum.id)

{:ok, topic, _post} =
  ElxrBB.Board.create_topic(%{
    forum_id: forum.id,
    user_id: ada.id,
    title: "Why processes?",
    body: "Because failure is local."
  })

flush()
#=> {:topic_created, %ElxrBB.Board.Topic{title: "Why processes?", ...}}

ElxrBB.Board.view_topic(topic.id)   #=> 1  (an ETS increment, not a write)
ElxrBB.Presence.track({:topic, topic.id}, ada.id, %{username: "ada"})
ElxrBB.Presence.count({:topic, topic.id})  #=> 1
```

Two nodes, to watch the interesting part:

```console
$ iex --sname a --cookie board -S mix
$ iex --sname b --cookie board -S mix
```

```elixir
# on b
iex(b@host)> Node.connect(:a@host)
iex(b@host)> ElxrBB.PubSub.subscribe({:forum, 1})

# on a
iex(a@host)> ElxrBB.PubSub.broadcast({:forum, 1}, :hello)

# on b
iex(b@host)> flush()
#=> :hello
```

## What this is a rewrite of

The 2023 version of this project was a Phoenix skeleton with `mix phx.gen.live`
output on top of it, written alongside a tutorial that described something
else. It never ran on two nodes, and there was nothing between the generated
LiveViews and `Repo` to test. Both the app and the tutorial are honest about
that history: see [CHANGELOG.md](CHANGELOG.md) and the
`archive/initial-attempt` branch.

This rewrite starts from the part that was missing — a domain worth putting a
web layer on — and adds the framework afterwards.

## Licence

GPL-3.0.
