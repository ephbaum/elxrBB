defmodule ElxrBBWeb.Router do
  use ElxrBBWeb, :router

  import ElxrBBWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ElxrBBWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", ElxrBBWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # Posting requires an account.
  scope "/", ElxrBBWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :forums_authenticated,
      on_mount: [{ElxrBBWeb.UserAuth, :require_authenticated}] do
      live "/forums/new", ForumLive.Form, :new
      live "/forums/:id/edit", ForumLive.Form, :edit
      live "/forums/:forum_id/topics/new", TopicLive.Form, :new
      live "/topics/:id/edit", TopicLive.Form, :edit
      live "/replies/:id/edit", ReplyLive.Form, :edit
    end
  end

  # Browsing the forums is public; the current scope is still mounted so the
  # templates can offer edit and delete controls to a post's author.
  scope "/", ElxrBBWeb do
    pipe_through :browser

    live_session :forums_public,
      on_mount: [{ElxrBBWeb.UserAuth, :mount_current_scope}] do
      live "/forums", ForumLive.Index, :index
      live "/forums/:id", ForumLive.Show, :show
      live "/topics/:id", TopicLive.Show, :show
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", ElxrBBWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:elxrbb, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ElxrBBWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", ElxrBBWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{ElxrBBWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", ElxrBBWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{ElxrBBWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
