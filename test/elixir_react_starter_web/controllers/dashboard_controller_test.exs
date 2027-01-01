defmodule ElixirReactStarterWeb.DashboardControllerTest do
  use ElixirReactStarterWeb.ConnCase, async: true

  describe "GET /dashboard" do
    @tag :authenticated
    test "renders the Dashboard Inertia page client-side only", %{conn: conn} do
      conn = get(conn, ~p"/dashboard")
      assert html_response(conn, 200)
      assert inertia_component(conn) == "Dashboard"
      assert conn.private[:inertia_ssr] == false
    end

    test "redirects to /login when not authenticated", %{conn: conn} do
      conn = get(conn, ~p"/dashboard")
      assert redirected_to(conn) == ~p"/login"
    end
  end
end
