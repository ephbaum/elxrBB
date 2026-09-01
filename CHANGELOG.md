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
