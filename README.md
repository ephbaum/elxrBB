# elxrBB

A forum application built with Elixir, Phoenix and LiveView — and the reference
implementation for the [elxrBB tutorial series](https://github.com/ephbaum/elxrBB-tutorial).

## Stack

| Layer | Choice |
|---|---|
| Language | Elixir 1.20 (OTP 28) |
| Framework | Phoenix 1.8 (LiveView 1.1) |
| Database | PostgreSQL 16 via Ecto |
| Auth | `mix phx.gen.auth` (scopes, magic links, sudo mode) |
| Styling | Tailwind CSS 4 + daisyUI, built with the standalone binaries |
| Assets | esbuild (no Node.js required) |

## Getting started

Prerequisites: Elixir 1.15+/OTP 26+ (1.20/28 recommended) and a running PostgreSQL.

```bash
mix setup          # deps, database, seeds, assets
mix phx.server     # or: iex -S mix phx.server
```

Then visit <http://localhost:4000>. Outbound mail in dev is captured by Swoosh —
read confirmation and magic-link emails at <http://localhost:4000/dev/mailbox>.

```bash
mix test           # test suite
mix precommit      # compile with warnings-as-errors, format, test
```

Database configuration lives in `config/dev.exs` and defaults to
`postgres:postgres@localhost/elxrbb_dev`.

## Project layout

```
lib/
├── elxrbb/            # contexts — business logic (Accounts, Forums, …)
├── elxrbb_web/        # router, controllers, LiveViews, components
└── elxrbb.ex
priv/repo/migrations/  # Ecto migrations
test/                  # ExUnit tests
```

## Project history

This project was restarted in October 2025 to align the codebase with the
tutorial and with modern Phoenix patterns. The original 2023 attempt — including
its Pow-based authentication and Docker setup — is preserved on the
`archive/initial-attempt` branch, and the original lessons are archived in the
tutorial repo under `docs/archive/original-lessons/`.

See [CHANGELOG.md](CHANGELOG.md) for the running log.

## Links

- Tutorial: <https://github.com/ephbaum/elxrBB-tutorial>
- Application: <https://github.com/ephbaum/elxrBB>

## License

Declared GPL-3.0 (see the project README history). The `LICENSE` file has not
been added to this repository yet — the tutorial repo carries CC BY-SA 4.0 for
its prose, which is not the right license for this code.
