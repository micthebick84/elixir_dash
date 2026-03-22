import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :netis_dash, NetisDash.Repo,
  username: "root",
  password: "dev123",
  hostname: "127.0.0.1",
  port: 3307,
  database: "netis_dash_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :netis_dash, NetisDashWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "55ybNmXY+8fy1Dm7sbQ6tYRx/3rFB6BMG0J2zZEGU+2tH29C+OvxPSrDTAii+VgV",
  server: false

# In test we don't send emails
config :netis_dash, NetisDash.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Disable EventPipeline (RabbitMQ) in test environment
config :netis_dash, NetisDash.Pipeline.EventPipeline,
  enabled: false

# Disable Collector in test environment
config :netis_dash, NetisDash.Collector, enabled: false
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
