defmodule ElxrBBWeb.Router do
  use ElxrBBWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ElxrBBWeb.Layouts, :root}
    plug :protect_from_forgery

    plug :put_secure_browser_headers, %{
      "content-security-policy" =>
        "default-src 'self'; base-uri 'self'; frame-ancestors 'self'; object-src 'none'"
    }
  end

  scope "/", ElxrBBWeb do
    pipe_through :browser

    live_session :public, on_mount: [ElxrBBWeb.Auth, ElxrBBWeb.Online, ElxrBBWeb.Unread] do
      live "/", ForumsLive
      live "/forums/:id", ForumLive
      live "/topics/:id", TopicLive
      live "/sign-in", SignInLive
      live "/sign-in/:token", LinkLive
    end

    live_session :members,
      on_mount: [{ElxrBBWeb.Auth, :required}, ElxrBBWeb.Online, ElxrBBWeb.Unread] do
      live "/settings", SettingsLive
      live "/notifications", NotificationsLive
    end

    post "/session", SessionController, :create
    post "/sign-out", SessionController, :delete
  end

  if Mix.env() == :dev do
    forward "/dev/mailbox", Plug.Swoosh.MailboxPreview
  end
end
