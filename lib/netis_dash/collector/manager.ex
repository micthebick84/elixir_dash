defmodule NetisDash.Collector.Manager do
  @moduledoc "Manages device workers: syncs device list from DB, starts/stops workers."
  use GenServer
  require Logger

  alias NetisDash.Nms
  alias NetisDash.Collector.WorkerSupervisor

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def device_diff(current_ids, db_ids) do
    to_start = MapSet.difference(db_ids, current_ids)
    to_stop = MapSet.difference(current_ids, db_ids)
    {to_start, to_stop}
  end

  @impl true
  def init(_opts) do
    config = Application.get_env(:netis_dash, NetisDash.Collector, [])
    sync_interval = Keyword.get(config, :sync_interval, 300_000)
    poll_interval = Keyword.get(config, :poll_interval, 60_000)

    state = %{
      device_ids: MapSet.new(),
      sync_interval: sync_interval,
      poll_interval: poll_interval
    }

    {:ok, state, {:continue, :initial_sync}}
  end

  @impl true
  def handle_continue(:initial_sync, state) do
    state = sync_devices(state)
    schedule_sync(state.sync_interval)
    {:noreply, state}
  end

  @impl true
  def handle_info(:sync, state) do
    state = sync_devices(state)
    schedule_sync(state.sync_interval)
    {:noreply, state}
  end

  defp sync_devices(state) do
    devices =
      try do
        Nms.list_collectible_devices()
      rescue
        e ->
          Logger.warning("[Manager] DB sync failed: #{inspect(e)}, keeping current workers")
          :error
      end

    if devices == :error, do: throw(:skip)

    db_ids = devices |> Enum.map(& &1.id) |> MapSet.new()
    {to_start, to_stop} = device_diff(state.device_ids, db_ids)

    Enum.each(to_stop, fn id ->
      Logger.info("[Manager] Stopping worker for #{id}")
      WorkerSupervisor.stop_worker(id)
    end)

    devices_to_start = Enum.filter(devices, &MapSet.member?(to_start, &1.id))

    Enum.each(devices_to_start, fn device ->
      jitter = :rand.uniform(state.poll_interval)
      Logger.info("[Manager] Starting worker for #{device.id} (jitter: #{jitter}ms)")
      WorkerSupervisor.start_worker(device, initial_delay: jitter)
    end)

    %{state | device_ids: db_ids}
  catch
    :skip -> state
  end

  defp schedule_sync(interval) do
    Process.send_after(self(), :sync, interval)
  end
end
