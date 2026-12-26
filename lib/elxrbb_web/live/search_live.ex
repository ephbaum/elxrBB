defmodule ElxrBBWeb.SearchLive do
  @moduledoc """
  Searches topics and posts.

  The form is an ordinary one that leads to `/search?q=…`. A search is a page with an
  address, so people can go back to it, or send it to someone.
  """

  use ElxrBBWeb, :live_view

  alias ElxrBB.Search
  alias ElxrBBWeb.{Limits, Param}

  @impl true
  def mount(_params, _session, socket) do
    %{address: ip} = get_connect_info(socket, :peer_data)
    {:ok, assign(socket, page_title: "Search", ip: ip)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    query = Search.clean(params["q"])
    before = Param.id(params, "before")

    limit = if query == "", do: :ok, else: Limits.search(socket.assigns.ip)
    search? = query != "" and limit == :ok

    posts = if search?, do: Search.posts(query, before: before), else: []
    topics = if search? and !before, do: Search.topics(query), else: []

    {:noreply,
     assign(socket, query: query, before: before, limit: limit, topics: topics, posts: posts)}
  end

  defp next(posts) do
    {post, _excerpt} = List.last(posts)
    post.id
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Search</h1>
      <form action={~p"/search"} role="search">
        <label for="q">Words to look for</label>
        <input type="search" id="q" name="q" value={@query} maxlength="200" required />
        <button>Search</button>
      </form>

      <p :if={@limit == :error} role="alert">Too many searches. Wait a minute.</p>
      <p :if={@limit == :ok and @query != "" and @topics == [] and @posts == []} role="status">
        Nothing {if @before, do: "more "}was found for “{@query}”.
      </p>

      <section :if={@topics != []} aria-labelledby="topics">
        <h2 id="topics">Topics</h2>
        <ul class="cards">
          <li :for={topic <- @topics} id={"topic-#{topic.id}"}>
            <.link navigate={~p"/topics/#{topic}"}>{topic.title}</.link>
          </li>
        </ul>
      </section>

      <section :if={@posts != []} aria-labelledby="posts">
        <h2 id="posts">Posts, newest first</h2>
        <ul class="cards">
          <li :for={{post, excerpt} <- @posts} id={"found-#{post.id}"}>
            <p class="meta">
              {post.user.username} in
              <.link navigate={~p"/topics/#{post.topic}?#{[from: post.id]}" <> "#post-#{post.id}"}>
                {post.topic.title}
              </.link>
              <.time at={post.inserted_at} />
            </p>
            <p>
              <%= for {kind, text} <- excerpt do %>
                <mark :if={kind == :match}>{text}</mark><span :if={kind == :text}>{text}</span>
              <% end %>
            </p>
          </li>
        </ul>
        <.page_link :if={Search.full?(@posts)} to={~p"/search?#{[q: @query, before: next(@posts)]}"}>
          Older posts
        </.page_link>
      </section>
    </Layouts.app>
    """
  end
end
