defmodule ElxrBBWeb.NotFoundError do
  @moduledoc "Raised for a page that does not exist. Phoenix answers with status 404."

  defexception message: "there is nothing at this address", plug_status: 404
end
