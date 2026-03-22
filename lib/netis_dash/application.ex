defmodule NetisDash.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    pipeline_config = Application.get_env(:netis_dash, NetisDash.Pipeline.EventPipeline, [])
    pipeline_enabled = Keyword.get(pipeline_config, :enabled, true)

    base_children = [
      NetisDashWeb.Telemetry,
      NetisDash.Repo,
      NetisDash.Cache.Redis,
      {DNSCluster, query: Application.get_env(:netis_dash, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: NetisDash.PubSub}
    ]

    pipeline_child = if pipeline_enabled, do: [NetisDash.Pipeline.EventPipeline], else: []

    collector_config = Application.get_env(:netis_dash, NetisDash.Collector, [])
    collector_enabled = Keyword.get(collector_config, :enabled, true)
    collector_child = if collector_enabled, do: [NetisDash.Collector.Supervisor], else: []

    children =
      base_children ++
      pipeline_child ++
      collector_child ++
      [
        # Start to serve requests, typically the last entry
        NetisDashWeb.Endpoint
      ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: NetisDash.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    NetisDashWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
