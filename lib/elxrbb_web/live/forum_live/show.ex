defmodule ElxrBBWeb.ForumLive.Show do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        {@forum.name}
        <:subtitle>{@forum.description}</:subtitle>
        <:actions>
          <.button navigate={~p"/forums"}>
            <.icon name="hero-arrow-left" /> All forums
          </.button>
          <.button :if={@current_scope} navigate={~p"/forums/#{@forum}/edit?return_to=show"}>
            <.icon name="hero-pencil-square" /> Edit forum
          </.button>
          <.button
            :if={@current_scope}
            variant="primary"
            navigate={~p"/forums/#{@forum}/topics/new"}
          >
            <.icon name="hero-plus" /> New topic
          </.button>
        </:actions>
      </.header>

      <div :if={@topics == []} class="py-12 text-center text-base-content/70">
        Nothing has been posted here yet.
      </div>

      <ul class="divide-y divide-base-300">
        <li :for={topic <- @topics} class="py-4">
          <div class="flex items-baseline justify-between gap-4">
            <div>
              <.link navigate={~p"/topics/#{topic}"} class="text-lg font-semibold link link-hover">
                {topic.title}
              </.link>
              <p class="text-sm text-base-content/70">
                started by {topic.user.username} · last post {format_datetime(topic.last_posted_at)}
              </p>
            </div>
            <span class="badge badge-ghost shrink-0">{reply_count(topic.replies_count)}</span>
          </div>
        </li>
      </ul>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    forum = Forums.get_forum!(id)

    {:ok,
     socket
     |> assign(:page_title, forum.name)
     |> assign(:forum, forum)
     |> assign(:topics, Forums.list_topics(forum))}
  end

  defp reply_count(1), do: "1 reply"
  defp reply_count(count), do: "#{count} replies"
end
