# Changelog

All notable changes to this project are documented in this file.

## [Unreleased]

### Lesson 4 — Threaded replies, sub-topics and voting

- Replies nest: a self-referencing `parent_id` plus a denormalized `depth`,
  capped at 5 levels by check constraints in the database as well as in the
  changeset. Deleting a reply deletes its subtree, which PostgreSQL handles
  through the self-reference.
- `Forums.list_reply_tree/3` returns a topic's replies as a tree with each
  reply's score, the reader's own vote, and a descendant count — two queries
  regardless of depth. Siblings can be ordered oldest, newest or top rated.
- Voting on topics and replies: one `votes` table with a check constraint
  enforcing exactly one target and partial unique indexes giving each user one
  vote per post. Casting the same vote twice takes it back.
- Topic listings carry scores and can be sorted by them.
- A `<.vote_buttons>` component, recursive thread rendering, and inline reply
  forms that open under the reply being answered.
- Vote and reply events verify that the id the client sent belongs to the topic
  the LiveView is showing.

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
  scopes, magic-link login, email confirmation, sudo mode.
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
- Added the GPL-3.0 LICENSE file the README has always referred to.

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
