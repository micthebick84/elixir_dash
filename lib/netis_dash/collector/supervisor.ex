defmodule NetisDash.Collector.Supervisor do
  @moduledoc "Top-level supervisor for the Collector subsystem."
  use Supervisor

  def start_link(init_arg) do
    Supervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    children = [
      {Registry, keys: :unique, name: NetisDash.Collector.Registry},
      NetisDash.Collector.WorkerSupervisor,
      NetisDash.Collector.Publisher,
      NetisDash.Collector.Manager
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end
end
