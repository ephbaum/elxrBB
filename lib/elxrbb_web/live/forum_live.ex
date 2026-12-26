defmodule ElxrBBWeb.ForumLive do
  @moduledoc "One forum and its topics."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events}
  alias ElxrBBWeb.{NotFoundError, Param}

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:forum, id})

    case Board.fetch_forum(id) do
      {:ok, forum} -> {:ok, socket |> assign(forum: forum, page_title: forum.name) |> load()}
      {:error, _reason} -> raise NotFoundError
    end
  end

  @impl true
  def handle_info({:event, _event}, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    assign(socket, topics: Board.list_topics(socket.assigns.forum.id))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account}>
      <h1>{@forum.name}</h1>
      <p :if={@forum.description}>{@forum.description}</p>
      <p :if={@topics == []}>There are no topics yet.</p>
      <ul class="cards">
        <li :for={topic <- @topics} id={"topic-#{topic.id}"}>
          <h2><.link navigate={~p"/topics/#{topic}"}>{topic.title}</.link></h2>
          <p class="meta">
            by {topic.user.username}
          </p>
          <p class="meta">
            {count(topic.post_count, "post")} · {count(topic.view_count, "view")}
          </p>
        </li>
      </ul>
    </Layouts.app>
    """
  end
end
