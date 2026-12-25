defmodule ElxrBBWeb.SignInTest do
  use ElxrBBWeb.ConnCase, async: true

  import Swoosh.TestAssertions

  alias ElxrBB.{Accounts, Presence}

  test "a new person signs in from start to finish", %{conn: conn} do
    name = "new#{System.unique_integer([:positive])}"
    {:ok, page, _html} = live(conn, "/sign-in")
    page |> form("#link-form", link: %{email: "#{name}@example.com"}) |> render_submit()
    assert has_element?(page, "#sent[role=status]", "#{name}@example.com")

    Oban.drain_queue(queue: :email)

    assert_email_sent(fn email ->
      [link] = Regex.run(~r"/sign-in/\S+", email.text_body)
      send(self(), {:link, link})
    end)

    assert_received {:link, link}

    {:ok, page, _html} = live(conn, link)
    register = form(page, "#register-form", user: %{username: "a!"})
    assert render_submit(register) =~ "may only contain letters"
    page |> form("#register-form", user: %{username: name}) |> render_submit()

    conn = page |> form("#sign-in-form") |> follow_trigger_action(conn)
    assert redirected_to(conn) == "/"

    {:ok, page, _html} = live(conn, "/")
    assert has_element?(page, "nav", name)
    assert has_element?(page, ".flash[role=status]", "You are signed in.")
  end

  test "a used link leads back to the form", %{conn: conn} do
    {_conn, _user} = sign_in(conn, "ada")
    link = Accounts.create_link("ada@example.com")

    assert conn |> post("/session", %{"token" => link}) |> redirected_to() == "/"
    assert conn |> post("/session", %{"token" => link}) |> redirected_to() == "/sign-in"
    assert {:error, {:live_redirect, %{to: "/sign-in"}}} = live(conn, "/sign-in/#{link}")
  end

  test "a member can set a password and sign in with it", %{conn: conn} do
    name = "ada#{System.unique_integer([:positive])}"
    {member, _user} = sign_in(conn, name)
    {:ok, page, _html} = live(member, "/settings")
    password = "correct horse battery"
    html = page |> form("#password-form", account: %{password: password}) |> render_submit()
    assert html =~ "Your password is set."

    attrs = %{"email" => "#{name}@example.com", "password" => password}
    assert conn |> post("/session", attrs) |> redirected_to() == "/"
    assert conn |> post("/session", %{attrs | "password" => "x"}) |> redirected_to() == "/sign-in"
    assert conn |> post("/session", %{"email" => ["odd"]}) |> redirected_to() == "/sign-in"
  end

  test "after five passwords the answer is no, even to the right one", %{conn: conn} do
    name = "eve#{System.unique_integer([:positive])}"
    {member, _user} = sign_in(conn, name)
    password = "correct horse battery"
    {:ok, page, _html} = live(member, "/settings")
    page |> form("#password-form", account: %{password: password}) |> render_submit()

    try_password = fn email, password ->
      conn = post(conn, "/session", %{"email" => email, "password" => password})

      Phoenix.Flash.get(conn.assigns.flash, :info) ||
        Phoenix.Flash.get(conn.assigns.flash, :error)
    end

    for _ <- 1..5, do: assert(try_password.("#{name}@example.com", "guess") =~ "is wrong")
    assert try_password.(" #{String.upcase(name)}@example.com", password) =~ "Too many attempts"
    assert try_password.(name <> <<255>>, password) =~ "is wrong"

    # A link still works, so nobody can lock a member out by guessing.
    link = Accounts.create_link("#{name}@example.com")
    assert conn |> post("/session", %{"token" => link}) |> redirected_to() == "/"
  end

  test "a stranger's mailbox gets three links, and then no more", %{conn: conn} do
    email = "bob#{System.unique_integer([:positive])}@example.com"

    ask = fn ->
      {:ok, page, _html} = live(conn, "/sign-in")
      page |> form("#link-form", link: %{email: email}) |> render_submit()
    end

    for _ <- 1..3, do: assert(ask.() =~ "We sent a link")
    assert ask.() =~ "Too many links"
  end

  test "settings are for members", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/sign-in"}}} = live(conn, "/settings")
  end

  test "signing out closes the pages that are open", %{conn: conn} do
    {:ok, token} = open_session(conn)
    conn = post(conn, "/session", %{"token" => token})
    ElxrBBWeb.Endpoint.subscribe(Plug.Conn.get_session(conn, :live_socket_id))

    conn = post(conn, "/sign-out")
    assert_receive %{event: "disconnect"}
    assert Plug.Conn.get_session(conn, :token) == nil

    {:ok, page, _html} = live(conn, "/")
    assert has_element?(page, "nav a", "Sign in")
  end

  test "a member is present under their own name", %{conn: conn} do
    {conn, user} = sign_in(conn, "ada")
    {:ok, _page, _html} = live(conn, "/")
    assert user.id in Presence.users(:board)
  end

  defp open_session(conn) do
    sign_in(conn, "ada")
    {:ok, Accounts.create_link("ada@example.com")}
  end
end
