defmodule ElxrBBWeb.ForumsLive do
  @moduledoc "The front page: every forum, and what happened lately."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Board.{Recent, Server}
  alias ElxrBB.Events

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Events.subscribe(:board)

    {:ok, assign(socket, forums: Server.list_forums(:board), recent: Recent.list())}
  end

  @impl true
  def handle_info({:event, event}, socket) do
    recent = Enum.take(Enum.uniq([event | socket.assigns.recent]), 20)
    {:noreply, assign(socket, forums: Server.list_forums(:board), recent: recent)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app online={@online}>
      <h1>Forums</h1>
      <p :if={@forums == []}>There are no forums yet.</p>
      <ul class="cards">
        <li :for={forum <- @forums}>
          <h2><.link navigate={~p"/forums/#{forum}"}>{forum.name}</.link></h2>
          <p :if={forum.description}>{forum.description}</p>
        </li>
      </ul>

      <section aria-labelledby="recent">
        <h2 id="recent">Recent activity</h2>
        <p :if={@recent == []}>Nothing has happened yet.</p>
        <ul>
          <li :for={event <- @recent}>{describe(event)} <.time at={event.at} /></li>
        </ul>
      </section>
    </Layouts.app>
    """
  end
end
