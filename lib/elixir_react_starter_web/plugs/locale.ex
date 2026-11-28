defmodule ElixirReactStarterWeb.Plugs.Locale do
  @moduledoc """
  Resolves the request locale, hands it to Gettext, and assigns it as
  `conn.assigns.locale`. Owns the `locale` cookie: `put_cookie/2` is how
  the locale switcher remembers an anonymous visitor's choice.

  Precedence:

    1. `user.locale` — the signed-in user's saved preference, which
       follows them across devices.
    2. The `locale` cookie — an anonymous visitor's last choice. It
       outlives logout, so the next visit honours it.
    3. The first supported language in `Accept-Language`.
    4. `ElixirReactStarter.Locale.default/0`.

  Runs after `UserAuth.fetch_current_user/2` in the browser pipeline.
  """

  @behaviour Plug

  import Plug.Conn
  import ElixirReactStarter.Locale, only: [is_supported: 1]

  alias ElixirReactStarter.Locale

  @cookie "locale"
  # 1 year, in seconds.
  @cookie_max_age 60 * 60 * 24 * 365

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    conn = fetch_cookies(conn)
    locale = resolve(conn, conn.assigns[:current_user])
    _ = Gettext.put_locale(ElixirReactStarterWeb.Gettext, locale)
    assign(conn, :locale, locale)
  end

  @doc """
  Remembers `locale` in a 1-year cookie. Readable from JavaScript
  (`http_only: false`) so the frontend can see the choice too.
  """
  @spec put_cookie(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def put_cookie(conn, locale) when is_supported(locale) do
    put_resp_cookie(conn, @cookie, locale,
      max_age: @cookie_max_age,
      http_only: false,
      same_site: "Lax"
    )
  end

  defp resolve(_conn, %{locale: locale}) when is_supported(locale), do: locale

  defp resolve(conn, _user) do
    case conn.cookies[@cookie] do
      locale when is_supported(locale) -> locale
      _ -> conn |> get_req_header("accept-language") |> from_accept_language()
    end
  end

  defp from_accept_language([header | _]) do
    header
    |> String.split(",")
    |> Enum.map(fn tag ->
      tag |> String.split(";") |> hd() |> String.trim() |> String.slice(0, 2)
    end)
    |> Enum.find(Locale.default(), &(&1 in Locale.supported()))
  end

  defp from_accept_language([]), do: Locale.default()
end
