defmodule ElxrBBWeb.TopicLive do
  @moduledoc "One topic and its posts."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events}
  alias ElxrBB.Board.{Thread, Views}
  alias ElxrBBWeb.{NotFoundError, Online, Param}

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:topic, id})

    case Board.fetch_topic(id) do
      {:ok, topic} ->
        if connected?(socket), do: Views.add(id)

        socket =
          socket
          |> Online.enter({:topic, id})
          |> assign(topic: topic, page_title: topic.title, news: nil)
          |> load()

        {:ok, socket}

      {:error, _reason} ->
        raise NotFoundError
    end
  end

  @impl true
  def handle_info({:event, event}, socket) do
    {:noreply, socket |> assign(news: describe(event)) |> load()}
  end

  defp load(socket) do
    posts = Board.list_posts(socket.assigns.topic.id)
    assign(socket, threads: Thread.build(posts))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account}>
      <h1>{@topic.title}</h1>
      <p class="meta" id="readers">{@readers} reading this now</p>
      <.threads threads={@threads} />
      <p class="news" role="status">{@news}</p>
    </Layouts.app>
    """
  end
end
