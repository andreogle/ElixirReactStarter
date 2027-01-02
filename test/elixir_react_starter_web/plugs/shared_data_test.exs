defmodule ElixirReactStarterWeb.Plugs.SharedDataTest do
  use ElixirReactStarterWeb.ConnCase, async: true

  describe "anonymous requests" do
    test "marks shared props and sends plain nil for socket_token (not once)", %{conn: conn} do
      conn = get(conn, ~p"/")

      assert html_response(conn, 200)
      assert Enum.sort(inertia_shared_props(conn)) == ["current_user", "locale", "socket_token"]
      assert inertia_props(conn).socket_token == nil
      assert inertia_once_props(conn) == %{}
    end
  end

  describe "authenticated requests" do
    @describetag :authenticated

    test "caches socket_token as a session-scoped once prop and skips re-sending when cached", %{
      conn: conn
    } do
      first = get(conn, ~p"/dashboard")

      assert html_response(first, 200)
      assert Enum.sort(inertia_shared_props(first)) == ["current_user", "locale", "socket_token"]
      assert is_binary(inertia_props(first).socket_token)

      [{once_key, %{"prop" => "socket_token", "expiresAt" => expires_at}}] =
        Map.to_list(inertia_once_props(first))

      assert String.starts_with?(once_key, "socket_token:")
      assert is_integer(expires_at)

      version = first.private.inertia_version
      assert is_binary(version)
      refute version == "1"

      cached =
        first
        |> recycle()
        |> put_req_header("x-inertia", "true")
        |> put_req_header("x-inertia-version", version)
        |> put_req_header("x-inertia-except-once-props", once_key)
        |> get(~p"/settings")

      assert json_response(cached, 200)
      refute Map.has_key?(inertia_props(cached), :socket_token)
      assert Map.has_key?(inertia_once_props(cached), once_key)
    end
  end
end
