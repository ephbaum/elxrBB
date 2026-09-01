# Changelog

## [Unreleased]

### Added — OTP core (2026-09)

Rebuilt the application from the domain outward, with no framework and no
dependencies.

- `ElxrBB.Board` — users, forums, topics, threaded replies; validation,
  soft deletes, locking and pinning; every change announced on PubSub.
- `ElxrBB.Board.Store` — a persistence behaviour, with an ETS implementation
  for development and test.
- `ElxrBB.PubSub` — cluster-wide subscribe/broadcast on `:pg`.
- `ElxrBB.Presence` — who's-online tracking, replicated per node and merged
  across the cluster; entries clean themselves up when a process or a node
  goes away.
- `ElxrBB.Counters` — ETS-backed write-hot counters, batched to a sink.
- 118 tests, including concurrency tests and multi-node cluster tests that
  start real peer VMs.

See `ARCHITECTURE.md` for why the core is dependency-free and what is
deliberately still missing (the Postgres store and the Phoenix layer).

### Changed — toolchain (2026-09)

- Moved from Elixir 1.14 / OTP 25 (2022, outside OTP's security window) to
  Elixir 1.20.4 / OTP 28.5.0.5. Pinned in `.tool-versions`; `mix.exs` now
  requires `~> 1.20`.
- Renamed `Store.record/0` to `Store.entity/0`; the old name shadowed a
  built-in type.
- Replaced a test that asserted `forum_topic(1) != topic_topic(1)`. Those are
  disjoint tuple types, so it could never fail. It now subscribes to a forum
  and broadcasts on a topic with the same id.
- `Schema.normalize/1` drops unknown string keys instead of passing them
  through as binaries, so it always returns an atom-keyed map.
- Simplified the store child spec in the supervision tree.

## [2025-10] — Restart, documentation only

The project was reset to a clean slate. The repository held a README and a
changelog and no code; the tutorial described lessons the application had never
implemented.

## [2023-04-09] — Original project

A Phoenix 1.7 skeleton with Pow authentication and `mix phx.gen.live` output
for forums, topics and replies, developed alongside a ChatGPT-written tutorial.
The generated code and the tutorial diverged early and never met again.

Preserved on the `archive/initial-attempt`, `feat/auth-by-username` and
`feat/forum-topic-reply` branches.
