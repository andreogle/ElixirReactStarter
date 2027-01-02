import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/elixir_react_starter start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :elixir_react_starter, ElixirReactStarterWeb.Endpoint, server: true
end

# Allow setting the session signing salt via env var in any environment
# (required in prod below; optional in dev if configured in config/dev.exs).
session_signing_salt =
  case System.get_env("SESSION_SIGNING_SALT") do
    value when is_binary(value) and value != "" -> value
    _other -> nil
  end

if session_signing_salt do
  config :elixir_react_starter, :session_signing_salt, session_signing_salt
end

if config_env() == :prod do
  # Tiny helper for the common "fetch env var, raise if missing" pattern.
  get_env! = fn name ->
    System.get_env(name) ||
      raise("environment variable #{name} is missing")
  end

  config :elixir_react_starter, ElixirReactStarterWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))]

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  database_url = get_env!.("DATABASE_URL")

  # Encrypt the DB connection by default. Production traffic to a managed
  # Postgres almost always crosses a network boundary, so TLS is on
  # unless explicitly disabled with DATABASE_SSL=false (e.g. a sidecar
  # proxy that already encrypts, or local-socket access).
  #
  # We verify the server certificate against the OS trust store and pin
  # the hostname (SNI) parsed from DATABASE_URL — so a MITM with a valid
  # cert for some *other* host can't intercept. Providers whose cert
  # chains aren't in the system store (some managed PG offer a private
  # CA) need either their CA added to the OS trust store or DATABASE_SSL=false.
  db_ssl =
    if System.get_env("DATABASE_SSL", "true") in ~w(true 1) do
      db_host = URI.parse(database_url).host || ""

      [
        verify: :verify_peer,
        cacerts: :public_key.cacerts_get(),
        server_name_indication: to_charlist(db_host),
        depth: 3,
        # Refuse to connect if the chain can't be verified, rather than
        # silently downgrading to an unauthenticated session.
        customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
      ]
    else
      false
    end

  config :elixir_react_starter, ElixirReactStarter.Repo,
    ssl: db_ssl,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # Trust forwarding headers for the client IP. Only turn this on when a
  # proxy in front of the app sets them on every request (Render, Fly, an
  # ALB, a k8s ingress) — on a directly-exposed server it would let callers
  # spoof their IP and slip the auth rate limits. See
  # `ElixirReactStarterWeb.Plugs.ClientIp`.
  #
  # TRUSTED_PROXIES is an optional comma-separated CIDR list, needed only for
  # proxies that reach the app from a *public* address; private and reserved
  # ranges are always treated as proxies.
  trusted_proxies =
    "TRUSTED_PROXIES"
    |> System.get_env("")
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)

  # CLIENT_IP_HEADERS overrides which header the caller's address is read
  # from. Behind a CDN that terminates on a *public* address — Cloudflare
  # being the common case — the default `x-forwarded-for` walk stops on the
  # CDN's edge and mistakes it for the caller, because only private and
  # reserved ranges are skipped automatically. Setting this to
  # `cf-connecting-ip` reads the address Cloudflare resolved instead, with
  # no chain to walk.
  # Set-but-empty falls back to the default rather than parsing to `[]`:
  # an empty header list is how the plug switches itself off, so honouring
  # it here would silently disable client-IP resolution instead of
  # configuring it.
  client_ip_headers =
    case "CLIENT_IP_HEADERS"
         |> System.get_env("")
         |> String.split(",", trim: true)
         |> Enum.map(&(&1 |> String.trim() |> String.downcase()))
         |> Enum.reject(&(&1 == "")) do
      [] -> ["x-forwarded-for"]
      headers -> headers
    end

  config :elixir_react_starter,
    trust_proxy_headers: System.get_env("TRUST_PROXY_HEADERS", "false") in ~w(true 1),
    trusted_proxies: trusted_proxies,
    client_ip_headers: client_ip_headers

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead. Generate one with `mix phx.gen.secret`.
  secret_key_base = get_env!.("SECRET_KEY_BASE")

  # Session signing salt — never hardcoded in the template so forked apps
  # can't share a salt. Generate once with `mix phx.gen.secret 32` and keep
  # stable across restarts so existing sessions stay valid.
  unless session_signing_salt do
    raise """
    environment variable SESSION_SIGNING_SALT is missing.
    Generate a unique salt with `mix phx.gen.secret 32` and set SESSION_SIGNING_SALT in your deploy environment.
    """
  end

  host = System.get_env("PHX_HOST") || "example.com"

  config :elixir_react_starter, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :elixir_react_starter, ElixirReactStarterWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :elixir_react_starter, ElixirReactStarterWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :elixir_react_starter, ElixirReactStarterWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # Outbound mail via Mailjet. `Swoosh.Adapters.Mailjet` ships with the
  # `:swoosh` package, so no extra mix dep is needed. The API client
  # (`Swoosh.ApiClient.Req`) is wired at compile time in config/prod.exs.
  #
  # Provision an API key + secret at https://app.mailjet.com/account/api_keys
  # and expose them as MAILJET_API_KEY / MAILJET_SECRET in the deploy env.
  config :elixir_react_starter, ElixirReactStarter.Mailer,
    adapter: Swoosh.Adapters.Mailjet,
    api_key: get_env!.("MAILJET_API_KEY"),
    secret: get_env!.("MAILJET_SECRET")

  # Sentry error monitoring. Both sides are opt-in: the SDK stays inert
  # unless its DSN env var is set, so a deploy without Sentry configured
  # simply reports nothing. Backend and frontend use separate Sentry
  # projects (separate DSNs); the frontend DSN is surfaced to the browser
  # via meta tags in root.html.heex (see ElixirReactStarterWeb.Plugs.SharedData).
  #
  # The Sentry environment is the deploy tier (staging/qa/production), taken
  # from DEPLOY_ENV — distinct from MIX_ENV, which is :prod for every
  # deployed tier. Defaults to "production" when unset.
  sentry_env = System.get_env("DEPLOY_ENV", "production")
  # Release defaults to the deploy's commit SHA. On Render that's
  # RENDER_GIT_COMMIT (provided at build and runtime), so neither needs to
  # be set by hand; SENTRY_RELEASE overrides it if you ever want to.
  sentry_release = System.get_env("SENTRY_RELEASE") || System.get_env("RENDER_GIT_COMMIT")
  # Keep in sync: assets/js/ssr.tsx derives the same environment and release
  # from the same variables for the SSR Node workers (separate runtime).

  if dsn = System.get_env("SENTRY_DSN") do
    config :sentry,
      dsn: dsn,
      environment_name: sentry_env,
      release: sentry_release
  end

  if dsn = System.get_env("SENTRY_DSN_FRONTEND") do
    config :elixir_react_starter, :sentry_client,
      dsn: dsn,
      environment: sentry_env,
      release: sentry_release
  end
end
