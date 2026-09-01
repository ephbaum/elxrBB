# Architecture

## The premise

A bulletin board is a good excuse to use Elixir and a bad excuse to use most
other things. Almost everything a busy board does is a concurrency problem
wearing a CRUD costume:

- **Who's online** is soft, ephemeral, per-connection state that should vanish
  when a connection does — and that a database is the wrong place to keep.
- **View counts** are the hottest writes in the system and the least important
  numbers on the page.
- **"Someone replied while you were reading"** is a push, not a poll.
- **A board that survives a bad deploy** wants failure to be local to one
  request rather than fatal to the process serving everyone.

phpBB solved all four with a table, a cron job, a page refresh, and hope. The
BEAM has better primitives for each. The point of this project is to use them,
and to be able to prove it.

## Layers

```
                    ┌──────────────────────────────────────┐
                    │  web (Phoenix / LiveView)  — planned  │
                    └───────────────┬──────────────────────┘
                                    │  ElxrBB.Board API + subscriptions
   ┌────────────────────────────────┴────────────────────────────────┐
   │  ElxrBB.Board — validation, rules, events                        │
   └────┬──────────────────────┬──────────────────────┬───────────────┘
        │                      │                      │
  ┌─────▼──────┐      ┌────────▼────────┐    ┌────────▼─────────┐
  │ Board.Store│      │  ElxrBB.PubSub  │    │  ElxrBB.Counters │
  │ (behaviour)│      │      (:pg)      │    │      (ETS)       │
  └─────┬──────┘      └────────┬────────┘    └──────────────────┘
        │                      │
  ┌─────▼──────┐      ┌────────▼────────┐
  │    ETS     │      │ ElxrBB.Presence │
  │  Postgres  │      │  (per-node CRDT)│
  │  (planned) │      └─────────────────┘
  └────────────┘
```

Nothing below the top layer knows what HTTP is. That is the whole reason the
layers are drawn this way: the same `create_post/1` serves a LiveView, an API
handler, an email-in gateway and a test, and none of them can accidentally
acquire their own copy of the rules.

## Why the core has no dependencies

Not minimalism. Three concrete properties:

1. **The domain is testable without infrastructure.** `mix test` needs no
   database, no message broker, no containers. The suite that proves the
   interesting behaviour runs in under a second, which is the difference
   between tests that get run and tests that get skipped.

2. **`:pg` and ETS are the right tools, not fallbacks.** `Phoenix.PubSub` is an
   excellent library that would sit on top of the same OTP facilities used
   here. Using them directly makes the mechanism legible, which matters for a
   project that is also a tutorial.

3. **Phoenix is a delivery layer, and the shape of the code should say so.**
   Adding it changes what the board can serve, not what it means. The first
   attempt at this project inverted that — the framework *was* the application —
   and it is why there was nothing left to salvage.

## Components

### `ElxrBB.PubSub` — `lib/elxrbb/pubsub.ex`

Cluster-wide subscribe/broadcast on `:pg`, OTP's process groups. `:pg`
replicates group membership to every connected node and removes members when
they die, so subscription needs no bookkeeping and no cleanup path. Topics are
tuples (`{:topic, 42}`) rather than strings: cheaper to build, impossible to
collide by accident.

Proven across real nodes in `test/elxrbb/cluster_test.exs`.

### `ElxrBB.Presence` — `lib/elxrbb/presence.ex`, `lib/elxrbb/presence/state.ex`

Who is reading what, right now. Each node owns a *slice* of the state and ships
it to peers as it changes:

```
%{node() => %{topic => %{key => %{ref => meta}}}}
```

Because a node only ever writes to its own slice, two nodes cannot disagree
about the same entry — merging is "take each node's word for its own slice",
which makes this a very small state-based CRDT with no conflict resolution to
get wrong. A node leaving is handled by deleting its slice: everyone who was
connected through it is gone too, which is exactly right.

Tracking processes are monitored, so a closed browser, a crashed LiveView and a
killed node all clean up through the same path. Reads are served from an ETS
table the server keeps warm, so rendering "42 users online" on a hot index page
never queues behind the presence server.

`ElxrBB.Presence.State` is pure and is tested on its own; the GenServer holds
only the process, the monitors and the replication.

### `ElxrBB.Counters` — `lib/elxrbb/counters.ex`

View counts, post counts, topic counts. Incremented with
`:ets.update_counter/3` — atomic, performed by the calling process, on a table
opened with `write_concurrency`. Ten thousand concurrent readers of a hot topic
do not queue behind anything and do not touch the database.

A flusher drains the accumulated deltas to a sink in batches. Draining
subtracts *exactly the delta it observed*, so increments landing mid-flush are
carried into the next window rather than clobbered. There is a test that hammers
this with concurrent writers and flushers.

The trade is explicit: if a node dies between flushes, that window of view
counts is gone. That is correct for view counts and wrong for posts, which is
why posts are written through the store instead.

### `ElxrBB.Board` and `ElxrBB.Board.Store`

`ElxrBB.Board` is the only module a web layer needs. It validates, writes
through the store, maintains the counters, and announces every change on
PubSub carrying the whole record — so a subscriber that already has the list
can prepend rather than re-query.

`ElxrBB.Board.Store` is the persistence boundary, addressed by a `kind` atom
(`:user`, `:forum`, `:topic`, `:post`). `Store.ETS` is the development and test
implementation, and demonstrates the read/write split the rest of the system
uses: **reads go straight to ETS from the calling process** and run in parallel
across all schedulers, while **writes go through one server** and get a total
order for free — so two people replying to the same topic in the same
millisecond cannot both read the same stale `last_post_at`.

The board's own validation lives in `ElxrBB.Board.Schema`: required, length,
format, inclusion. It is not an attempt to rebuild Ecto, and it will not become
one — when the Postgres store lands, Ecto comes with it for queries and
migrations, and these rules stay where they are so they keep applying to every
store.

## What is deliberately not built yet

- **`ElxrBB.Board.Store.Postgres`.** The behaviour exists and the ETS store
  implements it; the Postgres one is an additive change, not a rewrite.
- **The Phoenix / LiveView layer.** Forums index, topic view, composer, and a
  presence-backed "who's online" that already has a server to talk to.
- **Authentication.** `User` deliberately holds no credentials, so the board's
  idea of a person survives whatever authentication ends up being.
- **Search, attachments, moderation queue, notifications.** All of these want
  the event stream that now exists, and none of them want to be invented before
  there is a UI to hang them from.

> Both of the remaining infrastructure pieces need packages from hex.pm, which
> the sandbox this branch was written in cannot reach. The core was built first
> for the reasons above; the network constraint decided the ordering, not the
> design.

## Toolchain

Elixir 1.20.4 on Erlang/OTP 28.5.0.5, pinned in `.tool-versions`. `mix.exs`
requires `~> 1.20` — what has actually been run, rather than a wider range
nobody has tried. Elixir 1.20 needs OTP 27 or newer.

The core was first written against Elixir 1.14 / OTP 25, which is what the
sandbox had. Both are from 2022 and OTP 25 is outside the three-release
security window, so the toolchain was rebuilt from source before any of this
was worth publishing. The move cost two fixes: a `@type record` that shadowed a
built-in, and a test assertion comparing disjoint tuple types, which could
never have failed.

## Test strategy

- **Pure logic is tested pure.** `Presence.State` and `Board.Slug` have no
  processes in their tests.
- **Concurrency claims are tested concurrently.** Counters, simultaneous
  replies to one topic, simultaneous registrations of one username, and readers
  running against a topic while it is being written to.
- **Distribution claims are tested on real nodes.** `test/elxrbb/cluster_test.exs`
  starts peer VMs with `:peer`, boots the application on each, and asserts on
  cross-node broadcast, merged presence, and a node dying taking exactly its own
  users offline. They are tagged `:distributed` and run with
  `mix test --include distributed`.

That last file is the one that matters most. The first version of this project
described itself as distributed without ever running two of it.
