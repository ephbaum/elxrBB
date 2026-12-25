defmodule ElxrBBWeb.Layouts do
  @moduledoc "The parts that every page has in common."

  use ElxrBBWeb, :html

  alias ElxrBB.Board.Policy

  @doc "The HTML document around a page. It is sent once and never updated."
  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <.live_title default="elxrBB" suffix=" · elxrBB">{assigns[:page_title]}</.live_title>
        <link rel="stylesheet" href={~p"/app.css"} />
        <script defer src={~p"/vendor/phoenix.min.js"}>
        </script>
        <script defer src={~p"/vendor/phoenix_live_view.min.js"}>
        </script>
        <script defer src={~p"/vendor/phoenix_html.js"}>
        </script>
        <script defer src={~p"/app.js"}>
        </script>
      </head>
      <body>
        {@inner_content}
      </body>
    </html>
    """
  end

  @doc "The header and the main area. Each page puts its content inside."
  attr :flash, :map, required: true
  attr :online, :integer, required: true
  attr :account, :any, required: true, doc: "The account of the visitor, or nil"
  attr :unread, :integer, required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <a class="skip" href="#content">Skip to content</a>
    <header>
      <.link navigate={~p"/"}>elxrBB</.link>
      <span id="online">{@online} online</span>
      <nav aria-label="Account">
        <.link href={~p"/search"}>Search</.link>
        <.link :if={!@account} navigate={~p"/sign-in"}>Sign in</.link>
        <span :if={@account} id="unread" role="status">
          <.link href={~p"/notifications"}>
            Replies<span :if={@unread > 0}> ({@unread} new)</span>
          </.link>
        </span>
        <.link :if={@account && Policy.can?(@account.user, :read_audit_log)} href={~p"/audit"}>
          Audit log
        </.link>
        <.link :if={@account} href={~p"/settings"}>{@account.user.username}</.link>
        <.form :if={@account} for={%{}} id="sign-out" action={~p"/sign-out"}>
          <button>Sign out</button>
        </.form>
      </nav>
    </header>
    <main id="content" tabindex="-1">
      <p :if={text = Phoenix.Flash.get(@flash, :info)} class="flash" role="status">{text}</p>
      <p :if={text = Phoenix.Flash.get(@flash, :error)} class="flash" role="alert">{text}</p>
      {render_slot(@inner_block)}
    </main>
    """
  end
end
