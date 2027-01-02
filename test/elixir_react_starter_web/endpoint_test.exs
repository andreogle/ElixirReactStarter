defmodule ElixirReactStarterWeb.EndpointTest do
  use ExUnit.Case, async: false

  alias ElixirReactStarterWeb.Endpoint

  describe "session_signing_salt/0" do
    test "returns the configured signing salt" do
      salt = Endpoint.session_signing_salt()
      assert is_binary(salt) and byte_size(salt) > 0
    end

    test "raises with setup instructions when unconfigured or empty" do
      original = Application.get_env(:elixir_react_starter, :session_signing_salt)

      on_exit(fn ->
        Application.put_env(:elixir_react_starter, :session_signing_salt, original)
      end)

      for invalid <- [nil, ""] do
        Application.put_env(:elixir_react_starter, :session_signing_salt, invalid)

        assert_raise RuntimeError, ~r/mix phx\.gen\.secret 32.*SESSION_SIGNING_SALT/s, fn ->
          Endpoint.session_signing_salt()
        end
      end
    end
  end

  describe "static_headers/1" do
    test "returns long-lived immutable cache headers for content-hashed esbuild chunks" do
      conn = Plug.Test.conn(:get, "/assets/chunks/Dashboard-ABC123.js")

      assert Endpoint.static_headers(conn) == [
               {"cache-control", "public, max-age=31536000, immutable"}
             ]
    end

    test "returns no extra headers for non-chunk static files" do
      assert Endpoint.static_headers(Plug.Test.conn(:get, "/assets/app.js")) == []
      assert Endpoint.static_headers(Plug.Test.conn(:get, "/favicon.ico")) == []
    end
  end
end
