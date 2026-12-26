defmodule ElxrBBWeb.Components do
  @moduledoc "The pieces that pages are built from."

  use ElxrBBWeb, :html

  alias ElxrBB.Board.Event

  @doc "Shows a time, in a form that both people and programs can read."
  attr :at, DateTime, required: true

  def time(assigns) do
    ~H"""
    <time datetime={DateTime.to_iso8601(@at)}>{Calendar.strftime(@at, "%-d %b %Y, %H:%M")} UTC</time>
    """
  end

  @doc "A text field with its label, and with what is wrong with it."
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text"
  attr :rest, :global, include: ~w(autocomplete maxlength minlength required rows)

  def input(assigns) do
    assigns = assign(assigns, errors: Enum.map(assigns.field.errors, &error_text/1))

    ~H"""
    <label for={@field.id}>{@label}</label>
    <textarea
      :if={@type == "textarea"}
      id={@field.id}
      name={@field.name}
      aria-invalid={@errors != [] && "true"}
      aria-describedby={@errors != [] && "#{@field.id}-errors"}
      {@rest}
    >{Phoenix.HTML.Form.normalize_value("textarea", @field.value)}</textarea>
    <input
      :if={@type != "textarea"}
      type={@type}
      id={@field.id}
      name={@field.name}
      value={if @type != "password", do: @field.value}
      aria-invalid={@errors != [] && "true"}
      aria-describedby={@errors != [] && "#{@field.id}-errors"}
      {@rest}
    />
    <p :if={@errors != []} id={"#{@field.id}-errors"} class="error" role="alert">
      {Enum.join(@errors, ", ")}
    </p>
    """
  end

  # Ecto keeps the numbers apart: {"should be at least %{count}", count: 3}.
  defp error_text({message, opts}) do
    Regex.replace(~r/%{(\w+)}/, message, fn _, key ->
      to_string(opts[String.to_existing_atom(key)])
    end)
  end

  @doc """
  Shows threads as nested lists. Each thread shows its replies with this same function.

  A member gets buttons to reply, and to change their own posts.
  """
  attr :threads, :list, required: true
  attr :user_id, :integer, default: nil, doc: "The member who is looking, if any"

  def threads(assigns) do
    ~H"""
    <ol :if={@threads != []} class="threads">
      <li :for={%{post: post, replies: replies} <- @threads}>
        <article id={"post-#{post.id}"}>
          <p :if={post.deleted_at} class="deleted">This post was deleted.</p>
          <div :if={!post.deleted_at}>
            <p class="meta">
              <strong>{post.user.username}</strong>
              <.time at={post.inserted_at} />
              <span :if={post.edited_at}>(edited)</span>
            </p>
            <p class="body">{post.body}</p>
            <p :if={@user_id} class="actions">
              <button
                phx-click="reply"
                phx-value-id={post.id}
                aria-label={"Reply to #{post.user.username}"}
              >
                Reply
              </button>
              <button :if={post.user_id == @user_id} phx-click="edit" phx-value-id={post.id}>
                Edit
              </button>
              <button
                :if={post.user_id == @user_id}
                phx-click="delete"
                phx-value-id={post.id}
                data-confirm="Delete this post?"
              >
                Delete
              </button>
            </p>
          </div>
        </article>
        <.threads threads={replies} user_id={@user_id} />
      </li>
    </ol>
    """
  end

  @doc "Says in words what happened."
  @spec describe(Event.t()) :: String.t()
  def describe(%Event{} = event) do
    who = event.actor && event.actor.username

    case event.type do
      :user_joined -> "#{who} joined"
      :forum_created -> "The forum “#{event.record.name}” opened"
      :topic_started -> "#{who} started “#{event.record.title}”"
      :reply_posted -> "#{who} replied in “#{event.record.topic.title}”"
      :post_edited -> "#{who} edited a post in “#{event.record.topic.title}”"
      :post_deleted -> "#{who} deleted a post in “#{event.record.topic.title}”"
    end
  end

  @doc "Writes a number with its noun: `1 post`, `2 posts`."
  @spec count(non_neg_integer(), String.t()) :: String.t()
  def count(1, noun), do: "1 #{noun}"
  def count(n, noun), do: "#{n} #{noun}s"
end
