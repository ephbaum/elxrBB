defmodule ElxrBBWeb.Router do
  use ElxrBBWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, html: {ElxrBBWeb.Layouts, :root}
    plug :protect_from_forgery

    plug :put_secure_browser_headers, %{
      "content-security-policy" =>
        "default-src 'self'; base-uri 'self'; frame-ancestors 'self'; object-src 'none'"
    }
  end

  scope "/", ElxrBBWeb do
    pipe_through :browser

    live_session :public, on_mount: ElxrBBWeb.Online do
      live "/", ForumsLive
      live "/forums/:id", ForumLive
      live "/topics/:id", TopicLive
    end
  end
end
