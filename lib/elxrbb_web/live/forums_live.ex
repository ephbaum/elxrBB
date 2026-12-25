defmodule ElxrBBWeb.ForumsLive do
  @moduledoc "The front page: every forum, and what happened lately."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events}
  alias ElxrBB.Board.{Policy, Recent}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Events.subscribe(:board)

    account = socket.assigns.current_account
    socket = assign(socket, me: account && account.user, form: to_form(%{}, as: "forum"))
    {:ok, assign(socket, forums: Board.list_forums(), recent: Recent.list())}
  end

  @impl true
  def handle_event("open", %{"forum" => params}, %{assigns: %{me: %{id: id}}} = socket) do
    case Board.open_forum(id, params) do
      {:ok, forum} ->
        {:noreply, push_navigate(socket, to: ~p"/forums/#{forum}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: "forum"))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "You cannot do that.")}
    end
  end

  def handle_event("open", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:event, event}, socket) do
    recent = Enum.take(Enum.uniq([event | socket.assigns.recent]), 20)
    {:noreply, assign(socket, forums: Board.list_forums(), recent: recent)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>Forums</h1>
      <p :if={@forums == []}>There are no forums yet.</p>
      <ul class="cards">
        <li :for={forum <- @forums}>
          <h2><.link navigate={~p"/forums/#{forum}"}>{forum.name}</.link></h2>
          <p :if={forum.description}>{forum.description}</p>
        </li>
      </ul>

      <section :if={Policy.can?(@me, :open_forum)} aria-labelledby="new-forum">
        <h2 id="new-forum">Open a forum</h2>
        <.form for={@form} id="forum-form" phx-submit="open">
          <.input field={@form[:name]} label="Name" maxlength="120" required />
          <.input field={@form[:description]} label="Description" maxlength="1000" />
          <button>Open</button>
        </.form>
      </section>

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
