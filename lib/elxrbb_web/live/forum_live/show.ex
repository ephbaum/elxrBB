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

      <div class="flex justify-end">
        <form
          :if={@topics != []}
          id="topic-sort-form"
          phx-change="sort"
          class="flex items-center gap-2"
        >
          <label for="topic-order" class="text-sm text-base-content/70">Sort</label>
          <select id="topic-order" name="order" class="select select-sm select-bordered">
            <option value="activity" selected={@order == :activity}>Recent activity</option>
            <option value="score" selected={@order == :score}>Top rated</option>
          </select>
        </form>
      </div>

      <ul class="divide-y divide-base-300">
        <li :for={topic <- @topics} class="py-4">
          <div class="flex items-baseline justify-between gap-4">
            <div class="flex items-baseline gap-3">
              <span
                class={[
                  "min-w-8 text-right text-sm font-semibold tabular-nums",
                  topic.score > 0 && "text-success",
                  topic.score < 0 && "text-error"
                ]}
                aria-label={"Score #{topic.score}"}
              >
                {topic.score}
              </span>
              <div>
                <.link navigate={~p"/topics/#{topic}"} class="text-lg font-semibold link link-hover">
                  {topic.title}
                </.link>
                <p class="text-sm text-base-content/70">
                  started by {topic.user.username} · last post {format_datetime(topic.last_posted_at)}
                </p>
              </div>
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
     |> assign(:order, :activity)
     |> load_topics()}
  end

  @impl true
  def handle_event("sort", %{"order" => order}, socket) when order in ~w(activity score) do
    {:noreply,
     socket
     |> assign(:order, String.to_existing_atom(order))
     |> load_topics()}
  end

  def handle_event("sort", _params, socket), do: {:noreply, socket}

  defp load_topics(socket) do
    %{forum: forum, order: order} = socket.assigns

    user =
      case socket.assigns.current_scope do
        %{user: user} -> user
        _ -> nil
      end

    assign(socket, :topics, Forums.list_topics(forum, order_by: order, as: user))
  end

  defp reply_count(1), do: "1 reply"
  defp reply_count(count), do: "#{count} replies"
end
