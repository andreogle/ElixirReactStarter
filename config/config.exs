# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :inertia,
  endpoint: ElixirReactStarterWeb.Endpoint,
  static_paths: ["/assets/app.js", "/assets/css/app.css"],
  history: [encrypt: true],
  ssr: true,
  raise_on_ssr_failure: true,
  # Stamp the per-request CSP nonce (Plugs.ContentSecurityPolicy) on the
  # <script> that carries the page data, like every other inline script.
  csp_nonce_assign_key: :csp_nonce

config :elixir_react_starter,
  ecto_repos: [ElixirReactStarter.Repo],
  generators: [timestamp_type: :utc_datetime],
  supported_locales: ~w(en es),
  default_locale: "en"

# Use Tzdata as the IANA time-zone database. Required for
# DateTime.shift_zone/2 to work with named zones (e.g. "Europe/London",
# "America/Sao_Paulo").
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

# Oban powers background jobs and scheduled maintenance.
config :elixir_react_starter, Oban,
  repo: ElixirReactStarter.Repo,
  engine: Oban.Engines.Basic,
  queues: [default: 10],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 7},
    {Oban.Plugins.Cron,
     crontab: [
       {"0 * * * *", ElixirReactStarter.Workers.PruneUserTokensWorker}
     ]}
  ]

# Configure the endpoint
config :elixir_react_starter, ElixirReactStarterWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: ElixirReactStarterWeb.ErrorHTML, json: ElixirReactStarterWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: ElixirReactStarter.PubSub,
  live_view: [signing_salt: "c16iCWOT"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :elixir_react_starter, ElixirReactStarter.Mailer, adapter: Swoosh.Adapters.Local

# Sender of every transactional email: {display name, address}. Set the real
# address per project (or per environment in the env config files).
config :elixir_react_starter, :mail_from, {"ElixirReactStarter", "noreply@example.com"}

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.28.2",
  elixir_react_starter: [
    # --conditions=production picks the "production" branch of every
    # subpath in package.json `exports` blocks. Some packages gate
    # their dist files behind development/production conditions —
    # without this, esbuild errors on subpath imports.
    #
    # --loader:.woff2=file copies any bundled font files into
    # priv/static/assets and rewrites their CSS URLs to point at them.
    # --asset-names puts them in chunks/ alongside lazy chunks so the
    # directory layout stays predictable.
    args:
      ~w(js/app.tsx --bundle --chunk-names=chunks/[name]-[hash] --splitting --format=esm  --target=es2020 --conditions=production --loader:.woff2=file --asset-names=chunks/[name]-[hash] --outdir=../priv/static/assets --external:/fonts/* --external:/images/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  elixir_react_starter_ssr: [
    # SSR is Node-side; it never executes React.lazy callbacks, so
    # any CSS / fonts that those chunks pull in are dead weight here.
    # The empty loaders short-circuit them so esbuild can still
    # statically trace the dynamic imports without choking on assets
    # it would otherwise need a browser-loader for.
    args:
      ~w(js/ssr.tsx --bundle --platform=node --format=cjs --conditions=production --loader:.css=empty --loader:.woff2=empty --outdir=../priv),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.5",
  elixir_react_starter: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Sentry error monitoring (backend). The DSN is set per-environment in
# config/runtime.exs — without it the SDK is inert, so dev/test report
# nothing. Errors only: no tracing/spans are configured. `before_send`
# limits structured user and request data on every event (see
# ElixirReactStarter.Sentry).
config :sentry,
  enable_source_code_context: true,
  root_source_code_paths: [File.cwd!()],
  before_send: {ElixirReactStarter.Sentry, :before_send},
  # Report failed Oban jobs (cron check-in monitoring left off — errors only).
  integrations: [oban: [capture_errors: true]]

# Route OTP/Logger crash reports into Sentry: Bandit request crashes and
# Oban job failures both surface here. Attached at boot by
# ElixirReactStarter.Application via `Logger.add_handlers(:elixir_react_starter)`.
# Keeps the SDK defaults (level: :error, capture_log_messages: false, and
# the Bandit domain excluded so PlugCapture doesn't double-report) — we only
# widen the metadata so the correlation IDs we already log ride along.
config :elixir_react_starter, :logger, [
  {:handler, :sentry, Sentry.LoggerHandler,
   %{
     config: %{
       metadata: [:request_id, :user_id]
     }
   }}
]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
