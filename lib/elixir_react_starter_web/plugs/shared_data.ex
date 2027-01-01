defmodule ElixirReactStarterWeb.Plugs.SharedData do
  @moduledoc """
  Inertia plug that assigns the shared props every page receives:

    * `current_user` — `UserJSON.data/1`, or `nil` when anonymous.
    * `locale` — the request locale resolved by `Plugs.Locale`.
    * `socket_token` — a signed token cached client-side as an Inertia once
      prop for the user's session; plain `nil` when anonymous so logout
      clears the cached token and the frontend skips wiring up the socket.

  All three use `assign_shared_prop/3`, emitting `sharedProps` metadata so
  Inertia v3 instant visits carry global props forward while page props load.

  The flash isn't a prop: Inertia puts `conn.assigns.flash` on the page
  object itself (`page.flash` on the frontend).

  Runs after `:fetch_current_user` and `Plugs.Locale` in the browser
  pipeline so `conn.assigns[:current_user]` and `:locale` are populated.
  """

  import Inertia.Controller

  alias ElixirReactStarterWeb.Endpoint
  alias ElixirReactStarterWeb.UserJSON
  alias ElixirReactStarterWeb.UserSocket

  # Refresh the cached once-prop a day before `UserSocket` expires the token.
  @socket_token_buffer_seconds 24 * 3600

  def init(opts), do: opts

  def call(conn, _opts) do
    user = conn.assigns[:current_user]

    conn
    # Layout assign (not an Inertia prop): root.html.heex stamps the
    # frontend Sentry DSN into meta tags that app.tsx reads before booting.
    # nil when unconfigured, so the tags (and the SDK) are simply absent.
    |> Plug.Conn.assign(
      :sentry_client,
      Application.get_env(:elixir_react_starter, :sentry_client)
    )
    |> assign_shared_prop(:current_user, fn -> user && UserJSON.data(user) end)
    |> assign_shared_prop(:locale, conn.assigns.locale)
    |> assign_shared_prop(:socket_token, socket_token_prop(user))
  end

  # Plain `nil` when anonymous (not wrapped in `inertia_once`) so navigating
  # to a guest page on logout clears any previously cached token. When signed
  # in, key the once prop by user ID so even an account switch gets a fresh
  # token without re-signing on every Inertia navigation.
  defp socket_token_prop(nil), do: nil

  defp socket_token_prop(user) do
    ttl = max(UserSocket.max_age() - @socket_token_buffer_seconds, 3600)

    inertia_once(
      fn -> Phoenix.Token.sign(Endpoint, UserSocket.token_salt(), user.id) end,
      as: "socket_token:#{user.id}",
      until: ttl
    )
  end
end
