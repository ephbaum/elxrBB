defmodule ElxrBBWeb.PageController do
  use ElxrBBWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
