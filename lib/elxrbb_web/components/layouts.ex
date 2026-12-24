defmodule ElxrBBWeb.Layouts do
  @moduledoc "The parts that every page has in common."

  use ElxrBBWeb, :html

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
  attr :online, :integer, required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <a class="skip" href="#content">Skip to content</a>
    <header>
      <.link navigate={~p"/"}>elxrBB</.link>
      <span id="online">{@online} online</span>
    </header>
    <main id="content" tabindex="-1">
      {render_slot(@inner_block)}
    </main>
    """
  end
end
