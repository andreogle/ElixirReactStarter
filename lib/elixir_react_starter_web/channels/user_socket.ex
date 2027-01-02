defmodule ElixirReactStarterWeb.UserSocket do
  @moduledoc """
  The persistent WebSocket every authenticated tab opens. Auth is by
  signed `Phoenix.Token` minted in `ElixirReactStarterWeb.Plugs.SharedData`
  as an Inertia once prop, bound to the active session's SHA3-256 hash so
  revoked sessions cannot reconnect.

  `id/1` returns a deterministic per-user topic so `disconnect/1` can
  force-disconnect every tab a given user has open on password change,
  password reset, or account deletion.
  """

  use Phoenix.Socket

  alias ElixirReactStarter.Accounts
  alias ElixirReactStarterWeb.Endpoint

  channel "global", ElixirReactStarterWeb.GlobalChannel
  channel "user:*", ElixirReactStarterWeb.UserChannel

  # 7 days. The client refreshes the token via Inertia once-prop expiry or
  # session rotation; the upper bound prevents long-stolen tokens from being
  # replayed.
  @max_age 7 * 24 * 3600

  @impl Phoenix.Socket
  def connect(%{"token" => token}, socket, _connect_info) do
    case Phoenix.Token.verify(Endpoint, token_salt(), token, max_age: @max_age) do
      {:ok, {user_id, token_hash}} ->
        if Accounts.session_token_hash_active?(user_id, token_hash) do
          {:ok, assign(socket, :user_id, user_id)}
        else
          :error
        end

      _other ->
        :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl Phoenix.Socket
  def id(socket), do: "user_socket:#{socket.assigns.user_id}"

  @doc """
  Signs a socket auth token bound to `user_id` and the SHA3-256 hash of
  `raw_session_token` (never embedding the raw session token).
  """
  def sign_token(user_id, raw_session_token) when is_binary(raw_session_token) do
    token_hash = Accounts.hash_session_token(raw_session_token)
    Phoenix.Token.sign(Endpoint, token_salt(), {user_id, token_hash})
  end

  @doc """
  Force-disconnects every open WebSocket tab for `user_id`.
  """
  def disconnect(user_id) do
    Endpoint.broadcast("user_socket:#{user_id}", "disconnect", %{})
  end

  @doc """
  Maximum token age in seconds accepted by `connect/3`.
  """
  def max_age, do: @max_age

  @doc """
  The salt used by both signing and verification.
  Exposed as a function so callers can't drift on the string literal.
  """
  def token_salt, do: "user socket"
end
