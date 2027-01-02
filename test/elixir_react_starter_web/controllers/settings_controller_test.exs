defmodule ElixirReactStarterWeb.SettingsControllerTest do
  use ElixirReactStarterWeb.ConnCase, async: true

  # The failure-path tests (wrong password, etc.) intentionally emit
  # Logger.warning. Capture them — ExUnit still attaches captured
  # output to any failing test for debugging.
  @moduletag :capture_log

  import Swoosh.TestAssertions

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.Endpoint

  describe "GET /settings" do
    @tag :authenticated
    test "renders the Settings Inertia page client-side only", %{conn: conn} do
      conn = get(conn, ~p"/settings")
      assert html_response(conn, 200)
      assert inertia_component(conn) == "Settings"
      assert conn.private[:inertia_ssr] == false
    end

    test "redirects to /login when not authenticated", %{conn: conn} do
      conn = get(conn, ~p"/settings")
      assert redirected_to(conn) == ~p"/login"
    end
  end

  describe "PUT /settings/email" do
    @tag :authenticated
    test "requests a change: mails new + old, leaves the record untouched", %{
      conn: conn,
      user: user
    } do
      conn =
        put(conn, ~p"/settings/email", %{
          current_password: "valid_password123",
          email: "new@example.com"
        })

      assert redirected_to(conn) == ~p"/settings"
      # Delivered in order: confirmation link to the new inbox, then a
      # heads-up to the old one.
      old_email = user.email
      assert_email_sent(fn email -> assert {_, "new@example.com"} = List.first(email.to) end)
      assert_email_sent(fn email -> assert {_, ^old_email} = List.first(email.to) end)
      # Address only changes after confirmation.
      assert Accounts.get_user_by_email(user.email)
      refute Accounts.get_user_by_email("new@example.com")
    end

    @tag :authenticated
    test "rejects an incorrect current password", %{conn: conn, user: user} do
      conn =
        put(conn, ~p"/settings/email", %{current_password: "wrong", email: "new@example.com"})

      assert redirected_to(conn) == ~p"/settings"
      assert_no_email_sent()
      assert Accounts.get_user_by_email(user.email)
    end

    @tag :authenticated
    test "rejects missing params", %{conn: conn} do
      conn = put(conn, ~p"/settings/email", %{})
      assert redirected_to(conn) == ~p"/settings"
      assert_no_email_sent()
    end
  end

  describe "GET /settings/email/apply-change" do
    @tag :authenticated
    test "applies the pending change for a valid token", %{conn: conn, user: user} do
      {:ok, raw_token} =
        Accounts.request_email_change(user, "valid_password123", "new@example.com")

      conn = get(conn, ~p"/settings/email/apply-change?token=#{raw_token}")

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email("new@example.com")
      refute Accounts.get_user_by_email(user.email)
    end

    @tag :authenticated
    test "rejects an invalid token without changing the email", %{conn: conn, user: user} do
      conn = get(conn, ~p"/settings/email/apply-change?token=bogus")

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email(user.email)
    end

    @tag :authenticated
    test "rejects a missing token", %{conn: conn, user: user} do
      conn = get(conn, ~p"/settings/email/apply-change")

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email(user.email)
    end
  end

  describe "PUT /settings/password" do
    @tag :authenticated
    test "updates the password, disconnects open sockets, and keeps the current browser logged in",
         %{conn: conn, user: user} do
      topic = "user_socket:#{user.id}"
      :ok = Endpoint.subscribe(topic)

      conn =
        put(conn, ~p"/settings/password", %{
          current_password: "valid_password123",
          password: "brand_new_pw"
        })

      assert redirected_to(conn) == ~p"/settings"
      assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect", payload: %{}}
      # Browser stays logged in (new session token issued).
      assert get_session(conn, "user_token")
      # New password works.
      assert Accounts.get_user_by_email_and_password(user.email, "brand_new_pw")
    end

    @tag :authenticated
    test "rejects an incorrect current password", %{conn: conn, user: user} do
      conn =
        put(conn, ~p"/settings/password", %{
          current_password: "wrong",
          password: "brand_new_pw"
        })

      assert redirected_to(conn) == ~p"/settings"
      # Old password still works (no change happened).
      assert Accounts.get_user_by_email_and_password(user.email, "valid_password123")
    end

    @tag :authenticated
    test "rejects a short new password", %{conn: conn, user: user} do
      conn =
        put(conn, ~p"/settings/password", %{
          current_password: "valid_password123",
          password: "short"
        })

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email_and_password(user.email, "valid_password123")
    end

    @tag :authenticated
    test "rejects missing params", %{conn: conn, user: user} do
      conn = put(conn, ~p"/settings/password", %{})

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email_and_password(user.email, "valid_password123")
    end
  end

  describe "DELETE /settings/account" do
    @tag :authenticated
    test "deletes the user, disconnects open sockets, and clears session and browser history", %{
      conn: conn,
      user: user
    } do
      topic = "user_socket:#{user.id}"
      :ok = Endpoint.subscribe(topic)

      conn = delete(conn, ~p"/settings/account", %{password: "valid_password123"})

      assert redirected_to(conn) == ~p"/"
      assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, event: "disconnect", payload: %{}}
      assert get_session(conn, "user_token") == nil
      refute Accounts.get_user_by_email(user.email)

      landed = conn |> recycle() |> get(~p"/")
      assert landed.private[:inertia_clear_history] == true
      assert html_response(landed, 200) =~ ~s("clearHistory":true)
    end

    @tag :authenticated
    test "rejects an incorrect password", %{conn: conn, user: user} do
      conn = delete(conn, ~p"/settings/account", %{password: "wrong"})

      assert redirected_to(conn) == ~p"/settings"
      assert get_session(conn, "user_token")
      assert Accounts.get_user_by_email(user.email)
    end

    @tag :authenticated
    test "rejects a missing password", %{conn: conn, user: user} do
      conn = delete(conn, ~p"/settings/account", %{})

      assert redirected_to(conn) == ~p"/settings"
      assert Accounts.get_user_by_email(user.email)
    end
  end
end
