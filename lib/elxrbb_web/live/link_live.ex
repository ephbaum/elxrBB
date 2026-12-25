defmodule ElxrBBWeb.LinkLive do
  @moduledoc """
  The page behind a sign-in link.

  Opening it does not use up the link. Some mail programs open every link to check
  it, and the person would then find a link that no longer works.
  """

  use ElxrBBWeb, :live_view

  alias ElxrBB.Accounts

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    case Accounts.check_link(token) do
      {kind, email} ->
        form = to_form(%{}, as: "user")

        {:ok,
         assign(socket,
           page_title: "Sign in",
           kind: kind,
           email: email,
           token: token,
           form: form,
           ready: false
         )}

      :error ->
        message = "That link has been used, or is too old. Ask for a new one."
        {:ok, socket |> put_flash(:error, message) |> push_navigate(to: ~p"/sign-in")}
    end
  end

  @impl true
  def handle_event("register", %{"user" => params}, socket) do
    case Accounts.register(socket.assigns.token, params) do
      # Now the browser can send the other form, which signs the person in.
      {:ok, _user} ->
        {:noreply, assign(socket, ready: true)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: "user"))}

      {:error, :invalid_link} ->
        {:noreply, push_navigate(socket, to: ~p"/sign-in")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} online={@online} account={@current_account} unread={@unread}>
      <h1>{if @kind == :new, do: "Welcome", else: "Welcome back"}</h1>
      <p>You are signing in as {@email}.</p>

      <.form :if={@kind == :new} for={@form} id="register-form" phx-submit="register">
        <p>Choose the name that others will see beside your posts.</p>
        <.input field={@form[:username]} label="Username" autocomplete="nickname" required />
        <button>Create my account</button>
      </.form>

      <.form
        for={%{}}
        id="sign-in-form"
        action={~p"/session"}
        phx-trigger-action={@ready}
        hidden={@kind == :new}
      >
        <input type="hidden" name="token" value={@token} />
        <button>Sign in</button>
      </.form>
    </Layouts.app>
    """
  end
end
