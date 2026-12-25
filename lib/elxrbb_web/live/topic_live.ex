defmodule ElxrBBWeb.TopicLive do
  @moduledoc "One topic and its posts."

  use ElxrBBWeb, :live_view

  alias ElxrBB.{Board, Events, Notifications}
  alias ElxrBB.Board.{Policy, Thread, Views}
  alias ElxrBBWeb.{Limits, NotFoundError, Online, Param}
  alias Phoenix.LiveView.JS

  @impl true
  def mount(%{"id" => param}, _session, socket) do
    id = Param.id!(param)
    if connected?(socket), do: Events.subscribe(:board, {:topic, id})

    case Board.fetch_topic(id) do
      {:ok, topic} ->
        if connected?(socket) do
          Views.add(id)
          mark_read(socket.assigns.current_account, id)
        end

        socket =
          socket
          |> Online.enter({:topic, id})
          |> assign(topic: topic, page_title: topic.title, news: nil, me: me(socket))
          |> write(:topic)
          |> assign(focus: false)

        {:ok, socket}

      {:error, _reason} ->
        raise NotFoundError
    end
  end

  # Runs after `mount`, and again when a link leads to another page of the same topic.
  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, socket |> assign(from: Param.id(params, "from")) |> load()}
  end

  @impl true
  def handle_info({:event, event}, socket) do
    {:ok, topic} = Board.fetch_topic(socket.assigns.topic.id)
    {:noreply, socket |> assign(topic: topic, news: describe(event)) |> load()}
  end

  defp me(%{assigns: %{current_account: nil}}), do: nil
  defp me(%{assigns: %{current_account: account}}), do: account.user

  defp mark_read(nil, _topic_id), do: :ok
  defp mark_read(account, id), do: Notifications.mark_read(account.user_id, topic_id: id)

  # A page without a form can still send events. This is the check that counts.
  @impl true
  def handle_event(_event, _params, %{assigns: %{me: nil}} = socket) do
    {:noreply, socket}
  end

  def handle_event("reply", %{"id" => id}, socket), do: {:noreply, open(socket, :reply, id)}
  def handle_event("edit", %{"id" => id}, socket), do: {:noreply, open(socket, :edit, id)}
  def handle_event("remove", %{"id" => id}, socket), do: {:noreply, open(socket, :remove, id)}
  def handle_event("cancel", _params, socket), do: {:noreply, write(socket, :topic)}

  # Keeps what was typed, so that nothing is lost if the connection drops.
  def handle_event("typing", %{"post" => params}, socket) do
    {:noreply, fill(socket, params)}
  end

  def handle_event("save", %{"post" => params}, socket) do
    with :ok <- Limits.write(socket.assigns.me),
         {:ok, post} <- save(socket.assigns, params["body"]) do
      {:noreply, socket |> write(:topic) |> load() |> show(post)}
    else
      :error ->
        {:noreply, socket |> fill(params) |> put_flash(:error, "Not so fast. Wait a minute.")}

      {:error, %Ecto.Changeset{errors: errors}} ->
        errors = [body: errors[:body] || errors[:parent_id] || errors[:reason]]
        {:noreply, fill(socket, params, errors)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "You cannot do that.")}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    {:noreply, report(socket, Board.delete_post(Param.id!(id), socket.assigns.me.id))}
  end

  def handle_event("lock", _params, %{assigns: %{me: me, topic: topic}} = socket) do
    result =
      if topic.locked_at,
        do: Board.unlock_topic(topic.id, me.id),
        else: Board.lock_topic(topic.id, me.id)

    {:noreply, report(socket, result)}
  end

  defp report(socket, {:ok, _record}), do: socket
  defp report(socket, {:error, _reason}), do: put_flash(socket, :error, "You cannot do that.")

  # A new post can belong on another page. Go there, so that its author sees it.
  defp show(socket, post) do
    if Enum.any?(socket.assigns.posts, &(&1.id == post.id)),
      do: socket,
      else: push_patch(socket, to: page_path(socket.assigns.topic, post.id))
  end

  defp page_path(topic, from), do: ~p"/topics/#{topic}?#{[from: from]}" <> "#post-#{from}"

  # Who is writing always comes from the session, and never from the browser.
  defp save(%{writing: writing, topic: topic, me: %{id: me}}, body) do
    case writing do
      :topic -> Board.create_post(topic.id, me, %{body: body})
      {:reply, post} -> Board.create_post(topic.id, me, %{body: body, parent_id: post.id})
      {:edit, post} -> Board.edit_post(post.id, me, %{body: body})
      {:remove, post} -> Board.delete_post(post.id, me, body)
    end
  end

  defp open(socket, action, id) do
    case Enum.find(socket.assigns.posts, &(to_string(&1.id) == id and &1.deleted_at == nil)) do
      nil -> socket
      post -> write(socket, {action, post})
    end
  end

  # `writing` says what the form is for. With a new id, the browser sees a new field,
  # and `focus` moves the cursor into it.
  defp write(socket, writing) do
    body = with {:edit, post} <- writing, do: post.body, else: (_ -> "")

    form =
      to_form(%{"body" => body}, as: "post", id: "post-#{System.unique_integer([:positive])}")

    assign(socket, writing: writing, form: form, focus: true)
  end

  # The same form with other contents. It keeps its id, so the cursor stays in place.
  defp fill(socket, params, errors \\ []) do
    form = to_form(params, as: "post", id: socket.assigns.form.id, errors: errors)
    assign(socket, form: form)
  end

  defp label(:topic), do: "Reply to the topic"
  defp label({:reply, post}), do: "Reply to #{post.user.username}"
  defp label({:edit, _post}), do: "Edit your post"
  defp label({:remove, post}), do: "Why do you remove the post by #{post.user.username}?"

  defp load(socket) do
    %{topic: topic, from: from} = socket.assigns
    posts = Board.list_posts(topic.id, from: from)
    {previous, next} = Board.neighbours(topic.id, posts)
    assign(socket, posts: posts, threads: Thread.build(posts), previous: previous, next: next)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>{@topic.title}</h1>
      <p class="meta" id="readers">{@readers} reading this now</p>
      <.page_link :if={@previous} to={page_path(@topic, @previous)}>Earlier posts</.page_link>
      <.threads threads={@threads} user={@me} topic={@topic} />
      <.page_link :if={@next} to={page_path(@topic, @next)}>Later posts</.page_link>
      <p class="news" role="status">{@news}</p>

      <button :if={Policy.can?(@me, :lock, @topic)} phx-click="lock">
        {if @topic.locked_at, do: "Unlock this topic", else: "Lock this topic"}
      </button>
      <p :if={@topic.locked_at} id="locked">This topic is locked.</p>
      <p :if={@me && @me.suspended_at}>You are suspended and cannot write.</p>
      <p :if={!@me}><.link navigate={~p"/sign-in"}>Sign in</.link> to reply.</p>
      <.form
        :if={Policy.can?(@me, :reply, @topic)}
        for={@form}
        id="write"
        phx-change="typing"
        phx-submit="save"
      >
        <.input
          field={@form[:body]}
          type="textarea"
          label={label(@writing)}
          rows="5"
          required
          phx-mounted={@focus && JS.focus()}
        />
        <button phx-disable-with="Saving…">
          {if match?({:remove, _post}, @writing), do: "Remove", else: "Save"}
        </button>
        <button :if={@writing != :topic} type="button" phx-click="cancel">Cancel</button>
      </.form>
    </Layouts.app>
    """
  end
end
