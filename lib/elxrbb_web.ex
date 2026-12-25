defmodule ElxrBBWeb do
  @moduledoc """
  The setup that the web modules share.

  `use ElxrBBWeb, :live_view` is short for the lines in `live_view/0` below, and in
  the same way for `:router`, `:controller`, `:html` and `:verified_routes`.
  """

  def router do
    quote do
      use Phoenix.Router, helpers: false

      import Phoenix.LiveView.Router
      import Plug.Conn
      import Phoenix.Controller
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: []

      unquote(verified_routes())
    end
  end

  def live_view do
    quote do
      use Phoenix.LiveView

      import ElxrBBWeb.Components
      alias ElxrBBWeb.Layouts

      unquote(verified_routes())
    end
  end

  def html do
    quote do
      use Phoenix.Component

      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: ElxrBBWeb.Endpoint,
        router: ElxrBBWeb.Router,
        statics: ~w(app.css app.js vendor)
    end
  end

  defmacro __using__(which) when is_atom(which), do: apply(__MODULE__, which, [])
end
