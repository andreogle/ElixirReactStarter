defmodule ElixirReactStarterWeb.Plugs.LocaleTest do
  use ElixirReactStarterWeb.ConnCase, async: true

  alias ElixirReactStarterWeb.Plugs.Locale

  defp resolve(conn, user \\ nil) do
    conn |> assign(:current_user, user) |> Locale.call([])
  end

  describe "call/2" do
    test "picks the first supported language from Accept-Language", %{conn: conn} do
      conn = conn |> put_req_header("accept-language", "fr-FR,es-ES;q=0.9,en;q=0.5") |> resolve()
      assert conn.assigns.locale == "es"
      assert Gettext.get_locale(ElixirReactStarterWeb.Gettext) == "es"
    end

    test "falls back to the default locale without Accept-Language", %{conn: conn} do
      assert resolve(conn).assigns.locale == "en"
    end

    test "falls back to the default locale when no language is supported", %{conn: conn} do
      conn = conn |> put_req_header("accept-language", "fr-FR,de;q=0.9") |> resolve()
      assert conn.assigns.locale == "en"
    end

    test "prefers user.locale over the cookie and Accept-Language", %{conn: conn} do
      user = :user |> build(locale: "es") |> insert()

      conn =
        conn
        |> put_req_cookie("locale", "en")
        |> put_req_header("accept-language", "en")
        |> resolve(user)

      assert conn.assigns.locale == "es"
    end

    test "anonymous: the locale cookie beats Accept-Language", %{conn: conn} do
      conn =
        conn
        |> put_req_cookie("locale", "es")
        |> put_req_header("accept-language", "fr-FR,fr;q=0.9,en;q=0.5")
        |> resolve()

      assert conn.assigns.locale == "es"
    end

    test "anonymous: an unsupported cookie value is ignored", %{conn: conn} do
      conn =
        conn
        |> put_req_cookie("locale", "fr")
        |> put_req_header("accept-language", "es-ES,es;q=0.9")
        |> resolve()

      assert conn.assigns.locale == "es"
    end
  end

  describe "put_cookie/2" do
    test "writes a year-long cookie the frontend can read", %{conn: conn} do
      cookie = Locale.put_cookie(conn, "es").resp_cookies["locale"]

      assert cookie.value == "es"
      assert cookie.max_age == 60 * 60 * 24 * 365
      assert cookie.http_only == false
    end
  end
end
