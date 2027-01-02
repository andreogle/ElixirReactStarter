defmodule ElixirReactStarterWeb.UserAuth do
  @moduledoc """
  Session-based authentication: the browser-pipeline plugs plus the
  log-in/log-out helpers controllers call.

  ## Plugs

    * `fetch_current_user/2` — resolves the session token to a user
      (sliding the 60-day expiry forward on activity) and assigns
      `:current_user`.
    * `require_authenticated_user/2` — gate for authenticated routes;
      redirects to `/login`, stashing the requested GET path so log-in
      can return the user there afterwards.
    * `redirect_if_user_is_authenticated/2` — gate for guest-only routes
      (login, register, …); bounces signed-in users to `/dashboard`.

  ## Session handling

  `log_in_user/2` reads any stored return-to path, then renews the
  session (a fresh session id — fixation defence) before storing the new
  token; `log_out_user/1` deletes the token and renews again. Stored
  return-to paths are validated as local (`/…`, never `//…`) to prevent
  open redirects, and only GET requests are stored so a redirect can't
  replay a state-changing action.

  """

  import Plug.Conn
  import Phoenix.Controller

  import Inertia.Controller,
    only: [clear_history: 1, inertia_partial_reload?: 1, inertia_prefetch?: 1]

  use Gettext, backend: ElixirReactStarterWeb.Gettext

  use Phoenix.VerifiedRoutes,
    endpoint: ElixirReactStarterWeb.Endpoint,
    router: ElixirReactStarterWeb.Router

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.LocalPath

  @session_key "user_token"
  # Where we stash the URL the user was trying to reach when we bounced
  # them to /login. Read once by `log_in_user/2`, then cleared by
  # `renew_session/1` (which wipes the whole session).
  @return_to_key "user_return_to"

  # =============================================================================
  # Plugs
  # =============================================================================
  @doc """
  Reads the session token and assigns the current user (or nil) to the
  conn. Tags Sentry events from this request with the user's id.
  """
  def fetch_current_user(conn, _opts) do
    token = get_session(conn, @session_key)
    user = token && Accounts.get_user_by_session_token(token)
    Sentry.Context.set_user_context(%{id: user && user.id})
    assign(conn, :current_user, user)
  end

  @doc """
  Requires the user to be authenticated. Redirects to /login otherwise.

  Stashes the requested path in the session as `user_return_to` so
  `log_in_user/2` can bounce the user there after a successful login.
  Only deliberate GET page visits are saved — non-GET requests (which
  would replay state-changing actions), prefetches, and Inertia partial
  reloads are skipped. Only local paths are saved (open-redirect guard).
  """
  def require_authenticated_user(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
    else
      conn
      |> maybe_store_return_to()
      |> put_flash(:error, dgettext("app", "You must log in to access this page."))
      |> redirect(to: ~p"/login")
      |> halt()
    end
  end

  defp maybe_store_return_to(%Plug.Conn{method: "GET"} = conn) do
    if background_request?(conn) do
      conn
    else
      path = current_path(conn)
      if LocalPath.local?(path), do: put_session(conn, @return_to_key, path), else: conn
    end
  end

  defp maybe_store_return_to(conn), do: conn

  # Prefetches and Inertia partial reloads are not deliberate page visits;
  # saving their path when one lands right after logout would bounce the next
  # login to the previous user's page. `inertia_prefetch?/1` checks `Purpose`;
  # keep `Sec-Purpose` too for browser Speculation Rules.
  defp background_request?(conn) do
    inertia_prefetch?(conn) or
      inertia_partial_reload?(conn) or
      get_req_header(conn, "sec-purpose") == ["prefetch"]
  end

  @doc """
  Redirects authenticated users away from guest-only pages (login,
  register).
  """
  def redirect_if_user_is_authenticated(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
      |> redirect(to: ~p"/dashboard")
      |> halt()
    else
      conn
    end
  end

  # =============================================================================
  # Helpers for controllers
  # =============================================================================
  @doc """
  Returns the raw session token stored in the current session, or `nil`.
  """
  def session_token(conn), do: get_session(conn, @session_key)

  @doc """
  Logs the user in (`put_user_session/2`) and redirects either to `user_return_to` (if `require_authenticated_user`
  stored one) or to /dashboard.

  Reads `user_return_to` before the session is renewed, which clears the
  whole session, including that key.
  """
  def log_in_user(conn, user) do
    return_to = get_session(conn, @return_to_key)
    redirect_path = if LocalPath.local?(return_to), do: return_to, else: ~p"/dashboard"

    conn
    |> put_user_session(user)
    |> redirect(to: redirect_path)
  end

  @doc """
  Starts a fresh session for `user` without redirecting: renews the
  session (new id, cleared data) and stores a new session token. Use it
  to keep the current browser signed in after an action that revoked the
  user's tokens, such as a password change.
  """
  def put_user_session(conn, user) do
    token = Accounts.generate_user_session_token(user)

    conn
    |> renew_session()
    |> put_session(@session_key, token)
  end

  @doc """
  Logs the user out by deleting the token from the database, clearing the
  session, and instructing Inertia to clear encrypted browser history.
  """
  def log_out_user(conn) do
    token = get_session(conn, @session_key)
    token && Accounts.delete_user_session_token(token)

    conn
    |> renew_session()
    |> clear_history()
    |> redirect(to: ~p"/")
  end

  @doc """
  Renews the session by deleting the CSRF token, renewing the session
  ID, and clearing all session data.
  """
  def renew_session(conn) do
    delete_csrf_token()

    conn
    |> configure_session(renew: true)
    |> clear_session()
  end
end
