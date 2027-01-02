defmodule ElixirReactStarterWeb.Endpoint do
  # Capture exceptions raised in the plug pipeline and report them to
  # Sentry. Must sit above `use Phoenix.Endpoint`. Inert until a DSN is
  # configured (see config/runtime.exs).
  use Sentry.PlugCapture
  use Phoenix.Endpoint, otp_app: :elixir_react_starter

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  #
  # `secure: true` (enabled in prod via the :session_secure config) marks
  # the cookie Secure so it is never sent over plain HTTP. Left off in
  # dev/test so http://localhost keeps working.
  @session_options [
    store: :cookie,
    key: "_elixir_react_starter_key",
    signing_salt: {__MODULE__, :session_signing_salt, []},
    same_site: "Lax",
    secure: Application.compile_env(:elixir_react_starter, :session_secure, false)
  ]

  # User-authenticated socket for application channels (`global`,
  # `user:<id>`). Auth is by signed Phoenix.Token from SharedData. No
  # longpoll fallback — clients on networks that block WebSockets fall
  # back to plain Inertia until the network is fixed.
  socket "/socket", ElixirReactStarterWeb.UserSocket, websocket: true, longpoll: false

  # Serve at "/" the static files from "priv/static" directory.
  #
  # Production builds generate both Brotli and gzip siblings. Serve the
  # encoding the client accepts, preferring Brotli when both are supported.
  # Digested files (?vsn=d) and content-hashed esbuild chunks (assets/chunks/*)
  # are immutable across deploys, so browsers can cache them without
  # revalidation.
  plug Plug.Static,
    at: "/",
    from: :elixir_react_starter,
    brotli: not code_reloading?,
    gzip: not code_reloading?,
    cache_control_for_vsn_requests: "public, max-age=31536000, immutable",
    headers: {__MODULE__, :static_headers, []},
    only: ElixirReactStarterWeb.static_paths(),
    # Root-level filenames change after phx.digest; `only` matches exactly.
    only_matching: ~w(favicon- robots-),
    raise_on_missing_only: code_reloading?

  # Dev-only endpoints: LiveDashboard's LiveView socket and self-served
  # ex_doc (`mix docs` writes HTML + search index to `doc/`, gitignored).
  # `DocsIndexRedirect` bounces `/dev/docs` and `/dev/docs/` to
  # `/dev/docs/index.html` so relative links inside the generated HTML
  # resolve against the right directory.
  if Application.compile_env(:elixir_react_starter, :dev_routes) do
    socket "/live", Phoenix.LiveView.Socket,
      websocket: [connect_info: [session: @session_options]],
      longpoll: [connect_info: [session: @session_options]]

    plug ElixirReactStarterWeb.Plugs.DocsIndexRedirect
    plug Plug.Static, at: "/dev/docs", from: Path.expand("../../doc", __DIR__)
  end

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :elixir_react_starter
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  # Resolve the real client IP from forwarding headers before anything reads
  # `conn.remote_ip` — request logs, telemetry, Sentry context, and the auth
  # rate limiter all sit downstream. Inert unless the app is configured as
  # running behind a trusted proxy.
  plug ElixirReactStarterWeb.Plugs.ClientIp

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  # Attach request context (method, path, scrubbed params/headers) to any
  # Sentry event captured for this request. Must sit after Plug.Parsers so
  # the body is available. `scrub_params` extends the default scrubber to
  # drop the project's PII/secret params.
  plug Sentry.PlugContext, body_scrubber: {ElixirReactStarter.Sentry, :scrub_params}

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ElixirReactStarterWeb.Router

  @immutable_chunk_headers (if code_reloading? do
                              []
                            else
                              [{"cache-control", "public, max-age=31536000, immutable"}]
                            end)

  @doc """
  Returns the configured session signing salt, raising with setup instructions
  if missing so no hardcoded salt ships in the template.
  """
  def session_signing_salt do
    case Application.get_env(:elixir_react_starter, :session_signing_salt) do
      salt when is_binary(salt) and byte_size(salt) > 0 ->
        salt

      _other ->
        raise """
        Session signing salt is not configured.

        No signing salt is hardcoded in this template. Generate a unique salt
        once with:

            mix phx.gen.secret 32

        Then either export it as `SESSION_SIGNING_SALT` (required in production;
        also works in dev) or set it in your local config:

            config :elixir_react_starter, :session_signing_salt, "<your-salt>"
        """
    end
  end

  @doc """
  Sets long-lived immutable caching on content-hashed esbuild chunks
  (`assets/chunks/*`), which dynamic `import()` loads without `?vsn=d`.
  """
  def static_headers(%Plug.Conn{path_info: ["assets", "chunks" | _]}),
    do: @immutable_chunk_headers

  def static_headers(_conn), do: []
end
