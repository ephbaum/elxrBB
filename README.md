# elxrBB

A bulletin board written in Elixir, and the application that the
[elxrBB tutorial](https://github.com/ephbaum/elxrBB-tutorial) builds.

The tutorial starts with plain Elixir and OTP, then adds Phoenix, PostgreSQL,
Oban and accounts, and ends with a forum you could deploy. Each lesson is one
commit here. The tutorial's CI follows the lesson text and checks that it
produces exactly that commit.

## Where it stands

Lessons 1 to 9 are done. You can browse the forum, and it updates while you watch.
Visitors cannot write yet, so users, topics and replies are made from `iex`. There is
no database.

- The rules are plain functions. One supervised process makes the changes, and an
  ETS table holds the records. The board survives a crash of that process, but not a
  restart of the application.
- Each change is announced as an event, on every connected node.
- Each open page is a process that listens for events and counts as someone online.
- Post counts are always right. View counts are saved in batches.

## Run it

You need the Elixir and Erlang versions in `.tool-versions`.

```console
$ mix deps.get
$ mix check     # formatting, compiler warnings and all tests, including two nodes
$ iex -S mix phx.server
```

Open <http://localhost:4000>, then try this in `iex`:

```elixir
alias ElxrBB.Board.Server

# :board is the name of the board that the application starts.
{:ok, ada} = Server.create_user(:board, %{username: "ada"})
{:ok, forum} = Server.create_forum(:board, %{name: "Elixir & OTP"})

{:ok, topic} =
  Server.create_topic(:board, forum.id, ada.id, %{title: "Hello", body: "First post"})

Server.list_posts(:board, topic.id)
```

## History

The first attempt, from 2023, is on the `archive/initial-attempt` branch. See
[CHANGELOG.md](CHANGELOG.md) for what happened since.

## License

[GPL-3.0](LICENSE)
