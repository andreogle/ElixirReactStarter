defmodule ElixirReactStarterWeb.UserAuthTest do
  use ElixirReactStarterWeb.ConnCase, async: true

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.UserAuth

  @session_key "user_token"
  @return_to_key "user_return_to"

  setup %{conn: conn} do
    user = :user |> build() |> confirmed() |> insert()

    conn =
      conn
      |> Map.replace!(:secret_key_base, ElixirReactStarterWeb.Endpoint.config(:secret_key_base))
      |> init_test_session(%{})

    %{conn: conn, user: user}
  end

  describe "fetch_current_user/2" do
    test "assigns current_user when the session token is valid", %{conn: conn, user: user} do
      token = Accounts.generate_user_session_token(user)
      conn = conn |> put_session(@session_key, token) |> UserAuth.fetch_current_user([])

      assert conn.assigns.current_user.id == user.id
      assert Sentry.Context.get_all().user == %{id: user.id}
    end

    test "assigns nil when no token is present", %{conn: conn} do
      Sentry.Context.set_user_context(%{id: "previous-user"})
      conn = UserAuth.fetch_current_user(conn, [])
      assert conn.assigns.current_user == nil
      assert Sentry.Context.get_all().user == %{id: nil}
    end

    test "assigns nil for a token that doesn't match any session", %{conn: conn} do
      conn =
        conn
        |> put_session(@session_key, :crypto.strong_rand_bytes(32))
        |> UserAuth.fetch_current_user([])

      assert conn.assigns.current_user == nil
    end
  end

  describe "require_authenticated_user/2" do
    test "passes through when current_user is assigned", %{conn: conn, user: user} do
      conn = conn |> assign(:current_user, user) |> UserAuth.require_authenticated_user([])
      refute conn.halted
    end

    test "redirects to /login and stores return_to for GET", %{conn: conn} do
      conn =
        :get
        |> Plug.Test.conn("/some/page")
        |> Map.put(:secret_key_base, conn.secret_key_base)
        |> Plug.Session.call(
          Plug.Session.init(store: :cookie, key: "_test", signing_salt: "test")
        )
        |> fetch_session()
        |> Phoenix.Controller.fetch_flash()
        |> UserAuth.require_authenticated_user([])

      assert conn.halted
      assert redirected_to(conn) == ~p"/login"
      assert get_session(conn, @return_to_key) == "/some/page"
    end

    test "does not store return_to for non-GET requests", %{conn: conn} do
      conn =
        :post
        |> Plug.Test.conn("/some/page")
        |> Map.put(:secret_key_base, conn.secret_key_base)
        |> Plug.Session.call(
          Plug.Session.init(store: :cookie, key: "_test", signing_salt: "test")
        )
        |> fetch_session()
        |> Phoenix.Controller.fetch_flash()
        |> UserAuth.require_authenticated_user([])

      assert conn.halted
      assert redirected_to(conn) == ~p"/login"
      assert get_session(conn, @return_to_key) == nil
    end

    test "does not store return_to for prefetches or Inertia partial reloads", %{conn: conn} do
      version = get(conn, ~p"/").private.inertia_version

      for headers <- [
            [{"purpose", "prefetch"}],
            [{"sec-purpose", "prefetch"}],
            [
              {"x-inertia", "true"},
              {"x-inertia-version", version},
              {"x-inertia-partial-component", "Dashboard"},
              {"x-inertia-partial-data", "items,errors"}
            ],
            [
              {"x-inertia", "true"},
              {"x-inertia-version", version},
              {"x-inertia-partial-component", "Dashboard"},
              {"x-inertia-partial-except", "items"}
            ]
          ] do
        halted =
          :get
          |> Plug.Test.conn("/some/page")
          |> put_headers(headers)
          |> Map.put(:secret_key_base, conn.secret_key_base)
          |> Plug.Session.call(
            Plug.Session.init(store: :cookie, key: "_test", signing_salt: "test")
          )
          |> fetch_session()
          |> Phoenix.Controller.fetch_flash()
          |> Inertia.Plug.call([])
          |> UserAuth.require_authenticated_user([])

        assert halted.halted
        assert redirected_to(halted) == ~p"/login"
        assert get_session(halted, @return_to_key) == nil
      end
    end
  end

  describe "redirect_if_user_is_authenticated/2" do
    test "redirects to /dashboard when current_user is set", %{conn: conn, user: user} do
      conn = conn |> assign(:current_user, user) |> UserAuth.redirect_if_user_is_authenticated([])
      assert conn.halted
      assert redirected_to(conn) == ~p"/dashboard"
    end

    test "passes through when current_user is nil", %{conn: conn} do
      conn = conn |> assign(:current_user, nil) |> UserAuth.redirect_if_user_is_authenticated([])
      refute conn.halted
    end
  end

  describe "put_user_session/2" do
    test "renews the session and stores a token for the user", %{conn: conn, user: user} do
      conn = conn |> put_session(:stale, "data") |> UserAuth.put_user_session(user)

      assert get_session(conn, :stale) == nil
      assert Accounts.get_user_by_session_token(get_session(conn, @session_key)).id == user.id
      refute conn.halted
    end
  end

  describe "log_in_user/2" do
    test "rejects unsafe stored destinations and clears them on login", %{conn: conn, user: user} do
      for destination <- [
            "https://example.com",
            "//example.com",
            "/\\example.com",
            "/\t/example.com",
            "/%09/example.com",
            "/\n/example.com",
            "/\r/example.com",
            "relative",
            "",
            42
          ] do
        logged_in =
          conn |> put_session(@return_to_key, destination) |> UserAuth.log_in_user(user)

        assert redirected_to(logged_in) == ~p"/dashboard"
        assert get_session(logged_in, @return_to_key) == nil
        assert get_session(logged_in, @session_key)
      end
    end

    test "writes a session token and redirects to /dashboard", %{conn: conn, user: user} do
      conn = UserAuth.log_in_user(conn, user)

      assert redirected_to(conn) == ~p"/dashboard"
      assert get_session(conn, @session_key)
    end

    test "redirects to user_return_to when set", %{conn: conn, user: user} do
      conn =
        conn |> put_session(@return_to_key, "/somewhere?page=2") |> UserAuth.log_in_user(user)

      assert redirected_to(conn) == "/somewhere?page=2"
    end
  end

  describe "log_out_user/1" do
    test "deletes the session token, clears the session, and marks history for clearing", %{
      conn: conn,
      user: user
    } do
      token = Accounts.generate_user_session_token(user)
      conn = conn |> put_session(@session_key, token) |> UserAuth.log_out_user()

      assert redirected_to(conn) == ~p"/"
      assert get_session(conn, @session_key) == nil
      assert conn.private[:inertia_clear_history] == true
      refute Accounts.get_user_by_session_token(token)
    end
  end

  defp put_headers(conn, headers) do
    Enum.reduce(headers, conn, fn {key, value}, acc -> put_req_header(acc, key, value) end)
  end
end
