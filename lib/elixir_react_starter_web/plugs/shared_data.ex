defmodule ElixirReactStarterWeb.Plugs.SharedData do
  @moduledoc """
  Inertia plug that assigns the props every page receives:

    * `current_user` — `%{id, email, locale}`, or `nil` when anonymous.
    * `locale` — the request locale resolved by `Plugs.Locale`.
    * `socket_token` — a short-lived signed token the React realtime
      provider hands to `Phoenix.Socket` on connect; `nil` when
      anonymous so the frontend skips wiring up the socket.

  The flash isn't a prop: Inertia puts `conn.assigns.flash` on the page
  object itself (`page.flash` on the frontend).

  Runs after `:fetch_current_user` and `Plugs.Locale` in the browser
  pipeline so `conn.assigns[:current_user]` and `:locale` are populated.
  """

  import Inertia.Controller

  alias ElixirReactStarterWeb.Endpoint
  alias ElixirReactStarterWeb.UserSocket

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
    |> assign_prop(:current_user, fn -> serialize_user(user) end)
    |> assign_prop(:locale, conn.assigns.locale)
    # Sign only when the response includes the token. Redirects and partial
    # reloads that omit it need no new token.
    |> assign_prop(:socket_token, fn -> socket_token_for(user) end)
  end

  defp serialize_user(nil), do: nil

  defp serialize_user(user) do
    %{id: user.id, email: user.email, locale: user.locale}
  end

  # Signs a short-lived token the React realtime provider hands to
  # Phoenix.Socket on connect. `nil` for anonymous requests so the
  # provider can branch on `socket_token === null` and skip wiring up
  # the socket entirely.
  defp socket_token_for(nil), do: nil

  defp socket_token_for(user) do
    Phoenix.Token.sign(Endpoint, UserSocket.token_salt(), user.id)
  end
end
