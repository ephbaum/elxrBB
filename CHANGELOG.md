# Changelog

All notable changes to this project are documented in this file.

## [Unreleased]

### Lesson 3 — Forums, topics and replies

- `ElxrBB.Forums` context: forums, topics and replies, with public reads and
  author-only writes (`topic_owner?/2`, `reply_owner?/2`).
- Forum listings carry topic counts; topic listings carry reply counts and
  last-activity timestamps, computed by one aggregate subquery rather than an
  N+1 or a denormalized counter column.
- LiveViews: `/forums`, `/forums/:id` and `/topics/:id` are public;
  creating, editing and deleting live behind `require_authenticated_user`.
  Replies render from a LiveView stream and post without a page load.
- Cascading deletes enforced by PostgreSQL foreign keys.
- Seeds create five starter forums, idempotently.

### Lesson 2 — User accounts

- Authentication generated with `mix phx.gen.auth Accounts User users --live`:
  scopes, magic-link login, email confirmation, sudo mode. Replaces the
  planned Pow integration, which has had no release since January 2025 and
  predates the Phoenix 1.8 conventions.
- `users.username` and `users.bio`, with case-insensitive uniqueness via a
  unique index on `lower(username)`.
- `ElxrBB.Accounts.Username` generates `GerundAnimal` display names
  (544,116 combinations) from word lists vendored to `priv/data`, in constant
  time and always within the schema's length limit.
- Registration assigns a free username; the settings page lets users change it
  and write a bio. The nav bar shows the username rather than the email.

### Lesson 1 — Project scaffold

- Phoenix 1.8.13 application generated on Elixir 1.20 / OTP 28 with
  PostgreSQL, LiveView, Tailwind 4 + daisyUI and esbuild. No Node.js required.
- Application name `:elxrbb`, module namespace `ElxrBB` / `ElxrBBWeb`.

### Housekeeping

- README rewritten for the actual stack and the `mix setup` workflow.
- The README no longer links a LICENSE file; the repository does not have one
  yet, and the tutorial's CC BY-SA 4.0 text is not appropriate for code.

## [2023-04-09] — Original project

### Added
- Initial Phoenix project setup
- Pow authentication system
- User management with username and bio
- Docker configuration

### Notes
- Preserved in the `archive/initial-attempt` branch: 23 commits showing the
  development journey, and what was learned about AI-assisted development.

## Project restart (October 2025)

Restarted to align the codebase with the tutorial, use modern Phoenix
patterns, and provide an implementation each lesson is actually written
against. The 2023 work remains on `archive/initial-attempt`.
