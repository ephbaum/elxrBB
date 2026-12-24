defmodule ElxrBBWeb.ErrorHTML do
  @moduledoc """
  The page for a request that went wrong. `template` is `"404.html"`, `"500.html"` or
  another status.
  """

  use ElxrBBWeb, :html

  def render(template, assigns) do
    assigns =
      assign(assigns, :message, Phoenix.Controller.status_message_from_template(template))

    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>{@message}</title>
        <link rel="stylesheet" href={~p"/app.css"} />
      </head>
      <body>
        <main>
          <h1>{@message}</h1>
          <p><a href={~p"/"}>Go to the list of forums</a></p>
        </main>
      </body>
    </html>
    """
  end
end
