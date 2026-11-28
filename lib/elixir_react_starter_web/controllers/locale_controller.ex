defmodule ElixirReactStarterWeb.LocaleController do
  @moduledoc """
  Changes the request locale for both anonymous and authenticated
  users.

  Storage:
    * Always sets a 1-year `locale` cookie. This makes anonymous users'
      choice persist across visits, and gives authenticated users a
      fallback if they later log out.
    * If a user is signed in, also writes `user.locale` so the
      preference follows them across devices and sessions.

  The route lives outside `:require_authenticated_user` so the auth
  pages (Login, Register, ForgotPassword, etc.) can switch locale too.
  """

  use ElixirReactStarterWeb, :controller

  import ElixirReactStarter.Locale, only: [is_supported: 1]

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.LocalPath
  alias ElixirReactStarterWeb.Plugs.Locale

  action_fallback ElixirReactStarterWeb.FallbackController

  def update(conn, %{"locale" => locale}) when is_supported(locale) do
    case maybe_update_user(conn.assigns[:current_user], locale) do
      :ok ->
        conn
        |> Locale.put_cookie(locale)
        |> redirect(to: LocalPath.referer(conn) || ~p"/")

      {:error, _changeset} ->
        {:error, {:bad_request, dgettext("app", "Unsupported locale")}}
    end
  end

  def update(_conn, _params) do
    {:error, {:bad_request, dgettext("app", "Unsupported locale")}}
  end

  defp maybe_update_user(nil, _locale), do: :ok

  defp maybe_update_user(user, locale) do
    case Accounts.update_user_locale(user, %{locale: locale}) do
      {:ok, _user} -> :ok
      {:error, changeset} -> {:error, changeset}
    end
  end
end
