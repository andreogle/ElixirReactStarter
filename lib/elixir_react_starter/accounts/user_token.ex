defmodule ElixirReactStarter.Accounts.UserToken do
  @moduledoc """
  Schema for user tokens. Handles two token shapes:

    * Session tokens — 32 random bytes; the raw bytes go in the session
      cookie, the SHA3-256 hash is stored in the database. Sliding
      window of 60 days via `refreshed_at`.
    * Link tokens — 32 random bytes encoded as URL-safe base64; the
      raw string goes in an email link's query param, the SHA3-256
      hash of the raw string is stored in the database. Used for email
      confirmation, password reset, and email change (which also stashes
      the pending new address in `sent_to`). Expires after 1 hour.

  Tokens are never stored raw — only their hashes — so a database
  read can't be replayed against the application.
  """

  use Ecto.Schema

  import Ecto.Query

  @primary_key {:id, ElixirReactStarter.Ecto.UUIDv7, autogenerate: true}
  @foreign_key_type ElixirReactStarter.Ecto.UUIDv7

  @rand_size 32
  @session_validity_in_days 60
  @session_refresh_after_days 1
  @link_validity_in_hours 1

  # Every context a link token can carry. Guarded so a typo fails loudly
  # instead of issuing a token no verifier will ever accept.
  @link_contexts ~w(email_confirmation password_reset email_change)

  @typedoc "Purpose of a link token. `\"email_change\"` tokens also carry `sent_to`."
  @type link_context :: String.t()

  defguardp is_link_context(context) when context in @link_contexts

  schema "user_tokens" do
    field :token, :binary, redact: true
    field :context, :string
    # Pending new address for an "email_change" token; nil for every
    # other context. redact: true keeps it out of logs/inspect.
    field :sent_to, :string, redact: true
    field :refreshed_at, :utc_datetime

    belongs_to :user, ElixirReactStarter.Accounts.User

    timestamps(type: :utc_datetime, updated_at: false)
  end

  # =============================================================================
  # Session tokens
  # =============================================================================
  @doc """
  Builds a session token for the given user. Returns
  `{raw_token, %UserToken{}}` — the raw token goes in the session
  cookie; the struct (with SHA3-256 hash) is inserted into the DB.
  """
  def build_session_token(user) do
    token = :crypto.strong_rand_bytes(@rand_size)
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {token,
     %__MODULE__{
       token: hash(token),
       context: "session",
       user_id: user.id,
       refreshed_at: now
     }}
  end

  @doc """
  Query that finds the user for the given session token, provided the
  token is still valid (within #{@session_validity_in_days} days).
  """
  def verify_session_token_query(token) do
    hashed = hash(token)

    from t in __MODULE__,
      where: t.token == ^hashed and t.context == "session",
      where: t.refreshed_at > ago(^@session_validity_in_days, "day"),
      join: u in assoc(t, :user),
      select: u
  end

  @doc """
  Query checking whether a hashed session token is still active for `user_id`
  (within #{@session_validity_in_days} days).
  """
  def active_session_token_hash_query(user_id, hashed_token) when is_binary(hashed_token) do
    from t in __MODULE__,
      where:
        t.user_id == ^user_id and t.token == ^hashed_token and t.context == "session" and
          t.refreshed_at > ago(^@session_validity_in_days, "day"),
      select: true
  end

  @doc """
  Update query that slides the session's `refreshed_at` forward — but
  only if it hasn't been refreshed in the last
  #{@session_refresh_after_days} day(s). Active users stay logged in;
  inactive sessions expire after #{@session_validity_in_days} days.
  """
  def refresh_session_token_query(token) do
    hashed = hash(token)
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    from t in __MODULE__,
      where: t.token == ^hashed and t.context == "session",
      where: t.refreshed_at <= ago(^@session_refresh_after_days, "day"),
      update: [set: [refreshed_at: ^now]]
  end

  # =============================================================================
  # Email-link tokens (confirmation, password reset, email change)
  # =============================================================================
  @doc """
  Builds a URL-safe link token for the given user and context. Returns
  `{raw_token, %UserToken{}}` — the raw string goes in the email link
  (e.g. `https://app.example/confirm-email?token=...`), the struct
  (with SHA3-256 hash) is inserted into the DB.

  `sent_to` is the pending new address of an `"email_change"` token, so
  the click handler knows what to change the email to; the link is mailed
  to that address to prove the user controls it.
  """
  @spec build_link_token(ElixirReactStarter.Accounts.User.t(), link_context(), String.t() | nil) ::
          {String.t(), %__MODULE__{}}
  def build_link_token(user, context, sent_to \\ nil) when is_link_context(context) do
    raw_token = @rand_size |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {raw_token,
     %__MODULE__{
       token: hash(raw_token),
       context: context,
       sent_to: sent_to,
       user_id: user.id,
       refreshed_at: now
     }}
  end

  @doc """
  Query that finds the user for the given raw link token + context,
  provided the token is still valid (within
  #{@link_validity_in_hours} hour).
  """
  def verify_link_token_query(raw_token, context)
      when is_binary(raw_token) and is_link_context(context) do
    from t in __MODULE__,
      where: t.token == ^hash(raw_token) and t.context == ^context,
      where: t.inserted_at > ago(^@link_validity_in_hours, "hour"),
      join: u in assoc(t, :user),
      select: u
  end

  @doc """
  Query that finds the email-change token for the given raw token,
  scoped to a specific `user_id`, provided it's still valid (within
  #{@link_validity_in_hours} hour). Selects the token itself so the
  caller can read `sent_to`.
  """
  def verify_email_change_token_query(raw_token, user_id) when is_binary(raw_token) do
    from t in __MODULE__,
      where:
        t.token == ^hash(raw_token) and t.context == "email_change" and t.user_id == ^user_id,
      where: t.inserted_at > ago(^@link_validity_in_hours, "hour")
  end

  @doc """
  Query matching every token for a given user and context. Used to
  invalidate previous tokens before issuing a new one, and to consume
  the token after a successful verification.
  """
  def delete_user_tokens_by_context_query(user_id, context) do
    from t in __MODULE__,
      where: t.user_id == ^user_id and t.context == ^context
  end

  @doc """
  Query matching every expired token across all contexts: session tokens
  inactive past #{@session_validity_in_days} days and link tokens older
  than #{@link_validity_in_hours} hour(s).
  """
  def expired_tokens_query do
    from t in __MODULE__,
      where:
        (t.context == "session" and t.refreshed_at <= ago(^@session_validity_in_days, "day")) or
          (t.context in @link_contexts and t.inserted_at <= ago(^@link_validity_in_hours, "hour"))
  end

  @doc """
  Returns the SHA3-256 hash of a raw token.
  """
  def hash(token), do: :crypto.hash(:sha3_256, token)
end
