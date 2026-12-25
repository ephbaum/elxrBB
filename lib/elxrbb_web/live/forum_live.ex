defmodule ElxrBBWeb.ForumLive do
  @moduledoc "One forum and its topics."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events}
  alias ElxrBBWeb.{Limits, NotFoundError, Param}

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:forum, id})

    case Board.fetch_forum(id) do
      {:ok, forum} ->
        {:ok, socket |> assign(forum: forum, page_title: forum.name) |> start_form()}

      {:error, _reason} ->
        raise NotFoundError
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, socket |> assign(before: Param.id(params, "before")) |> load()}
  end

  @impl true
  def handle_info({:event, _event}, socket), do: {:noreply, load(socket)}

  # A page without a form can still send events. This is the check that counts.
  @impl true
  def handle_event(_event, _params, %{assigns: %{current_account: nil}} = socket) do
    {:noreply, socket}
  end

  # Keeps what was typed, so that nothing is lost if the connection drops.
  def handle_event("typing", %{"topic" => params}, socket) do
    {:noreply, assign(socket, form: to_form(params, as: "topic"))}
  end

  def handle_event("create", %{"topic" => params}, socket) do
    %{forum: forum, current_account: account} = socket.assigns

    socket = assign(socket, form: to_form(params, as: "topic"))

    with :ok <- Limits.write(account.user),
         {:ok, topic} <- Board.create_topic(forum.id, account.user_id, params) do
      {:noreply, push_navigate(socket, to: ~p"/topics/#{topic}")}
    else
      :error ->
        {:noreply, put_flash(socket, :error, "Not so fast. Wait a minute.")}

      {:error, %Ecto.Changeset{errors: errors}} ->
        {:noreply, assign(socket, form: to_form(params, as: "topic", errors: errors))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "You cannot do that.")}
    end
  end

  defp start_form(socket), do: assign(socket, form: to_form(%{}, as: "topic"))

  defp load(socket) do
    %{forum: forum, before: before} = socket.assigns
    topics = Board.list_topics(forum.id, before: before)
    assign(socket, topics: topics, next: Board.next_topics(forum.id, topics))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>{@forum.name}</h1>
      <p :if={@forum.description}>{@forum.description}</p>
      <.page_link :if={@before} to={~p"/forums/#{@forum}"}>Newest topics</.page_link>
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
      <.page_link :if={@next} to={~p"/forums/#{@forum}?#{[before: @next]}"}>
        Older topics
      </.page_link>

      <section aria-labelledby="new-topic">
        <h2 id="new-topic">Start a topic</h2>
        <p :if={!@current_account}><.link navigate={~p"/sign-in"}>Sign in</.link> to write.</p>
        <.form
          :if={@current_account}
          for={@form}
          id="write"
          phx-change="typing"
          phx-submit="create"
        >
          <.input field={@form[:title]} label="Title" maxlength="200" required />
          <.input field={@form[:body]} type="textarea" label="First post" rows="5" required />
          <button phx-disable-with="Posting…">Post</button>
        </.form>
      </section>
    </Layouts.app>
    """
  end
end
