defmodule NetisDash.Collector.DeviceWorker do
  @moduledoc "Per-device collection GenServer. Runs ICMP ping + SNMP polling on a timer."
  use GenServer
  require Logger

  alias NetisDash.Collector.{Ping, Publisher}

  def child_spec({device, opts}) do
    %{
      id: {__MODULE__, device.id},
      start: {__MODULE__, :start_link, [device, opts]},
      restart: :transient
    }
  end

  def start_link(device, opts \\ []) do
    name = {:via, Registry, {NetisDash.Collector.Registry, {:collector, device.id}}}
    GenServer.start_link(__MODULE__, {device, opts}, name: name)
  end

  # Public API for testing

  def determine_severity(metric, value, thresholds) do
    threshold = Map.get(thresholds, metric, %{warning: 70, critical: 90})

    cond do
      value >= threshold.critical -> "critical"
      value >= threshold.warning -> "warning"
      true -> "normal"
    end
  end

  def build_device_down_message(device_id, failures) do
    %{
      type: "device_down",
      device_id: device_id,
      severity: "critical",
      data: %{"reason" => "ping_timeout", "consecutive_failures" => failures}
    }
  end

  def build_messages(device_id, snmp_result, thresholds) do
    total_in = snmp_result.interfaces |> Enum.map(& &1.traffic_in) |> Enum.sum()
    total_out = snmp_result.interfaces |> Enum.map(& &1.traffic_out) |> Enum.sum()

    [
      %{
        type: "cpu_update",
        device_id: device_id,
        severity: determine_severity(:cpu, snmp_result.cpu_usage, thresholds),
        data: %{"cpu_usage" => snmp_result.cpu_usage}
      },
      %{
        type: "memory_update",
        device_id: device_id,
        severity: determine_severity(:memory, snmp_result.memory_usage, thresholds),
        data: %{"memory_usage" => snmp_result.memory_usage}
      },
      %{
        type: "traffic_update",
        device_id: device_id,
        severity: "normal",
        data: %{"traffic_in" => total_in, "traffic_out" => total_out}
      }
    ]
  end

  # Server callbacks

  @impl true
  def init({device, opts}) do
    config = Application.get_env(:netis_dash, NetisDash.Collector, [])
    poll_interval = Keyword.get(config, :poll_interval, 60_000)
    thresholds = Keyword.get(config, :thresholds, %{
      cpu: %{warning: 70, critical: 90},
      memory: %{warning: 75, critical: 90}
    })
    max_failures = Keyword.get(config, :max_consecutive_failures, 3)
    adapter = Application.get_env(:netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock)

    # Initial jitter to prevent thundering herd
    initial_delay = Keyword.get(opts, :initial_delay, :rand.uniform(poll_interval))
    Process.send_after(self(), :collect, initial_delay)

    state = %{
      device: device,
      poll_interval: poll_interval,
      thresholds: thresholds,
      max_failures: max_failures,
      adapter: adapter,
      ping_failures: 0
    }

    Logger.info("[Worker] Started for #{device.id} (delay: #{initial_delay}ms)")
    {:ok, state}
  end

  @impl true
  def handle_info(:collect, state) do
    state = do_collect(state)
    Process.send_after(self(), :collect, state.poll_interval)
    {:noreply, state}
  end

  defp do_collect(%{adapter: NetisDash.Collector.SNMP.Mock} = state) do
    # Mock 모드: ping 건너뛰고 바로 SNMP 폴링 (dev 환경에서 seed IP는 접근 불가)
    handle_ping_success(state)
  end

  defp do_collect(%{device: device} = state) do
    case Ping.ping(device.ip_address) do
      :ok ->
        handle_ping_success(state)

      :timeout ->
        handle_ping_failure(state)

      {:error, reason} ->
        Logger.warning("[Worker] #{device.id} ping error: #{inspect(reason)}")
        handle_ping_failure(state)
    end
  end

  defp handle_ping_success(%{device: device, adapter: adapter, thresholds: thresholds} = state) do
    case adapter.collect(device) do
      {:ok, result} ->
        messages = build_messages(device.id, result, thresholds)

        Enum.each(messages, fn msg ->
          json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
          Publisher.publish(json)
        end)

      {:error, reason} ->
        Logger.warning("[Worker] #{device.id} SNMP failed: #{inspect(reason)}")
    end

    %{state | ping_failures: 0}
  end

  defp handle_ping_failure(%{device: device, max_failures: max} = state) do
    failures = state.ping_failures + 1

    if failures == max do
      msg = build_device_down_message(device.id, failures)
      json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
      Publisher.publish(json)
    end

    %{state | ping_failures: failures}
  end
end
