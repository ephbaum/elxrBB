defmodule ElxrBBWeb.TopicLive do
  @moduledoc "One topic and its posts."

  use ElxrBBWeb, :live_view

  alias ElxrBB.Board.{Server, Thread, Views}
  alias ElxrBB.Events
  alias ElxrBBWeb.{NotFoundError, Online, Param}

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:topic, id})

    case Server.fetch_topic(:board, id) do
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
    posts = Server.list_posts(:board, socket.assigns.topic.id)
    assign(socket, threads: Thread.build(posts))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app online={@online}>
      <h1>{@topic.title}</h1>
      <p class="meta" id="readers">{@readers} reading this now</p>
      <.threads threads={@threads} />
      <p class="news" role="status">{@news}</p>
    </Layouts.app>
    """
  end
end
