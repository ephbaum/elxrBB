# elxrBB

A bulletin board written in Elixir, and the application that the
[elxrBB tutorial](https://github.com/ephbaum/elxrBB-tutorial) builds.

The tutorial starts with plain Elixir and OTP, then adds Phoenix, PostgreSQL,
Oban and accounts, and ends with a forum you could deploy. Each lesson is one
commit here. The tutorial's CI follows the lesson text and checks that it
produces exactly that commit.

## Where it stands

All 18 lessons are done. Anyone can read the forum, and it updates while you watch.
Members sign in with a link sent by email, and can start topics, reply, and edit or
delete their own posts. They are told about replies on every open page, and by email
if they have not looked after ten minutes. Moderators can remove posts, lock topics and
suspend members, and the audit log keeps what they did. Long topics have
pages, and there is a search. Members can delete their account: their name and email
address go, and their posts stay.

- PostgreSQL holds the board. Its constraints, transactions and row locks keep the
  data right when many people write at once.
- Each change is announced as an event, on every connected node, after it is saved.
- Work that must not be lost is an Oban job, saved in the same transaction as the
  change. Set `CHAT_URL` to a Slack webhook to post each new topic to a channel.
- Each open page is a process that listens for events and counts as someone online.
- Post counts are always right. View counts are saved in batches.

## Run it

You need the Elixir and Erlang versions in `.tool-versions`, and PostgreSQL on
`localhost` with the user `postgres` and the password `postgres`. If yours is
different, change `config/dev.exs` and `config/test.exs`.

```console
$ mix setup     # libraries, database and a few posts
$ mix check     # formatting, compiler warnings and all tests, including two nodes
$ iex -S mix phx.server
```

Open <http://localhost:4000> and sign in with any address. The email with the link
appears at <http://localhost:4000/dev/mailbox>.

A forum needs a first admin, who can then give roles to others. Make one in `iex`:

```elixir
user = ElxrBB.Repo.get_by!(ElxrBB.Board.User, username: "your name")
ElxrBB.Board.set_role(:system, user.id, :admin)
```

## Deploy it

One server with Docker is enough. Copy `.env.example` to `.env`, fill it in, and run:

```console
$ bin/deploy
```

This builds a release, migrates the database, and replaces two connected nodes one
after the other, behind a proxy that takes care of HTTPS. People can keep using the
forum in the meantime. To try it on your own computer, start from `.env.local.example`,
and run `docker compose up --detach mail` first.

You have to take care of backups yourself.

## History

The first attempt, from 2023, is on the `archive/initial-attempt` branch. See
[CHANGELOG.md](CHANGELOG.md) for what happened since.

## License

[GPL-3.0](LICENSE)
