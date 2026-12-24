defmodule ElxrBBWeb.ConnCase do
  @moduledoc """
  The setup for tests that ask for pages.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest

      @endpoint ElxrBBWeb.Endpoint
    end
  end

  setup do
    %{conn: Phoenix.ConnTest.build_conn()}
  end
end
