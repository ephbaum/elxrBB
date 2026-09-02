defmodule ElxrBBWeb.ReplyLiveTest do
  use ElxrBBWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ElxrBB.AccountsFixtures, only: [user_fixture: 0]
  import ElxrBB.ForumsFixtures

  alias ElxrBB.Forums

  describe "Form" do
    test "redirects anonymous visitors to log in" do
      reply = reply_fixture()

      assert {:error, {:redirect, %{to: "/users/log-in"}}} =
               live(build_conn(), ~p"/replies/#{reply}/edit")
    end

    test "an author can edit their reply", %{conn: conn} do
      user = user_fixture()
      reply = reply_fixture(user: user)

      {:ok, lv, html} = conn |> log_in_user(user) |> live(~p"/replies/#{reply}/edit")
      assert html =~ "Edit reply"

      assert {:error, {:live_redirect, %{to: to}}} =
               lv |> form("#reply-form", reply: %{body: "Second thoughts."}) |> render_submit()

      assert to == ~p"/topics/#{reply.topic_id}"
      assert Forums.get_reply!(reply.id).body == "Second thoughts."
    end

    test "an empty body is rejected", %{conn: conn} do
      user = user_fixture()
      reply = reply_fixture(user: user)

      {:ok, lv, _html} = conn |> log_in_user(user) |> live(~p"/replies/#{reply}/edit")

      assert lv |> form("#reply-form", reply: %{body: ""}) |> render_submit() =~
               "can&#39;t be blank"

      assert Forums.get_reply!(reply.id).body == "some reply"
    end

    test "another user is bounced out of the edit form", %{conn: conn} do
      reply = reply_fixture()

      assert {:error, {:live_redirect, %{to: to, flash: flash}}} =
               conn |> log_in_user(user_fixture()) |> live(~p"/replies/#{reply}/edit")

      assert to == ~p"/topics/#{reply.topic_id}"
      assert flash["error"] == "You can only edit your own replies."
    end
  end
end
