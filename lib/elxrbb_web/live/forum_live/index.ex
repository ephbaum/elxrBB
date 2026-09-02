defmodule ElxrBBWeb.ForumLive.Index do
  use ElxrBBWeb, :live_view

  alias ElxrBB.Forums

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Forums
        <:subtitle>Pick a forum to read its topics, or start one of your own.</:subtitle>
        <:actions>
          <.button :if={@current_scope} variant="primary" navigate={~p"/forums/new"}>
            <.icon name="hero-plus" /> New forum
          </.button>
        </:actions>
      </.header>

      <div :if={@forums == []} class="py-12 text-center text-base-content/70">
        No forums yet.
        <.link :if={@current_scope} navigate={~p"/forums/new"} class="link link-primary">
          Create the first one.
        </.link>
      </div>

      <ul class="divide-y divide-base-300">
        <li :for={forum <- @forums} class="py-4">
          <div class="flex items-baseline justify-between gap-4">
            <div>
              <.link navigate={~p"/forums/#{forum}"} class="text-lg font-semibold link link-hover">
                {forum.name}
              </.link>
              <p class="text-base-content/70">{forum.description}</p>
            </div>
            <span class="badge badge-ghost shrink-0">
              {topic_count(forum.topics_count)}
            </span>
          </div>
        </li>
      </ul>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Forums")
     |> assign(:forums, Forums.list_forums())}
  end

  defp topic_count(1), do: "1 topic"
  defp topic_count(count), do: "#{count} topics"
end
