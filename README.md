# elxrBB

A bulletin board written in Elixir, and the application that the
[elxrBB tutorial](https://github.com/ephbaum/elxrBB-tutorial) builds.

The tutorial starts with plain Elixir and OTP, then adds Phoenix, PostgreSQL,
Oban and accounts, and ends with a forum you could deploy. Each lesson is one
commit here. The tutorial's CI follows the lesson text and checks that it
produces exactly that commit.

## Where it stands

Lessons 1 to 3 are done. The board has users, forums, topics and replies. Its
rules are plain functions, and one process holds the current board. Nothing is
saved yet: when that process stops, the board is gone. There are no web pages.

## Run it

You need the Elixir and Erlang versions in `.tool-versions`. Nothing else is
required.

```console
$ mix check     # formatting, compiler warnings and tests
$ iex -S mix
```

```elixir
alias ElxrBB.Board.Server

{:ok, server} = Server.start_link()
{:ok, ada} = Server.create_user(server, %{username: "ada"})
{:ok, forum} = Server.create_forum(server, %{name: "Elixir & OTP"})

{:ok, topic} =
  Server.create_topic(server, forum.id, ada.id, %{title: "Hello", body: "First post"})

Server.list_posts(server, topic.id)
```

## History

The first attempt, from 2023, is on the `archive/initial-attempt` branch. See
[CHANGELOG.md](CHANGELOG.md) for what happened since.

## License

[GPL-3.0](LICENSE)
