# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :netis_dash,
  ecto_repos: [NetisDash.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :netis_dash, NetisDashWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: NetisDashWeb.ErrorHTML, json: NetisDashWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: NetisDash.PubSub,
  live_view: [signing_salt: "8fLS0uSu"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :netis_dash, NetisDash.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  netis_dash: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  netis_dash: [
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

# Collector Agent configuration
config :netis_dash, NetisDash.Collector,
  enabled: true,
  poll_interval: 60_000,
  sync_interval: 300_000,
  ping_timeout: 3_000,
  snmp_timeout: 5_000,
  max_consecutive_failures: 3,
  thresholds: %{
    cpu: %{warning: 70, critical: 90},
    memory: %{warning: 75, critical: 90}
  }

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
