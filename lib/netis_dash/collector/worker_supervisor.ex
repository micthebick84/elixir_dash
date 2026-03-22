defmodule NetisDash.Collector.WorkerSupervisor do
  @moduledoc "DynamicSupervisor for DeviceWorker processes."
  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  def start_worker(device, opts \\ []) do
    spec = {NetisDash.Collector.DeviceWorker, {device, opts}}
    DynamicSupervisor.start_child(__MODULE__, spec)
  end

  def stop_worker(device_id) do
    case Registry.lookup(NetisDash.Collector.Registry, {:collector, device_id}) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(__MODULE__, pid)
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
end
