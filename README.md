# elxrBB

A bulletin board written in Elixir, and the application that the
[elxrBB tutorial](https://github.com/ephbaum/elxrBB-tutorial) builds.

The tutorial starts with plain Elixir and OTP, then adds Phoenix, PostgreSQL,
Oban and accounts, and ends with a forum you could deploy. Each lesson is one
commit here. The tutorial's CI follows the lesson text and checks that it
produces exactly that commit.

## Where it stands

Lessons 1 to 8 are done. There are no web pages or database yet, but you can use
all of this from `iex`:

- Users, forums, topics and threaded replies. Authors can edit and delete their own
  posts.
- The rules are plain functions. One supervised process makes the changes, and an
  ETS table holds the records. The board survives a crash of that process, but not a
  restart of the application.
- Each change is announced as an event, on every connected node.
- A list of who is online, on every connected node.
- Post counts that are always right, and view counts that are saved in batches.

## Run it

You need the Elixir and Erlang versions in `.tool-versions`. Nothing else is
required.

```console
$ mix check     # formatting, compiler warnings and all tests, including two nodes
$ iex -S mix
```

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
