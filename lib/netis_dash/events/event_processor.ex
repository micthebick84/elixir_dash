defmodule NetisDash.Events.EventProcessor do
  @moduledoc "Processes raw RabbitMQ messages into structured events."

  alias NetisDash.Cache.DeviceStateStore

  def process(raw_message) when is_binary(raw_message) do
    with {:ok, decoded} <- Jason.decode(raw_message) do
      process_decoded(decoded)
    end
  end

  defp process_decoded(%{"type" => type, "device_id" => device_id} = msg) do
    severity = Map.get(msg, "severity", "info")
    data = Map.get(msg, "data", %{})
    timestamp = parse_timestamp(Map.get(msg, "timestamp"))

    update_cache(device_id, type, data)

    event = %{
      device_id: device_id,
      type: type,
      severity: severity,
      message: build_message(type, device_id, data),
      data: data,
      occurred_at: timestamp
    }

    {:ok, event}
  end

  defp process_decoded(_), do: {:error, :invalid_message}

  defp update_cache(device_id, _type, data) do
    case DeviceStateStore.get(device_id) do
      {:ok, nil} ->
        DeviceStateStore.put(device_id, Map.put(data, "device_id", device_id))

      {:ok, existing} ->
        DeviceStateStore.put(device_id, Map.merge(existing, data))

      _ ->
        :ok
    end
  end

  defp build_message("cpu_update", device_id, %{"cpu_usage" => cpu}),
    do: "#{device_id} CPU #{cpu}%"

  defp build_message("memory_update", device_id, %{"memory_usage" => mem}),
    do: "#{device_id} Memory #{mem}%"

  defp build_message("device_down", device_id, _),
    do: "#{device_id} 통신 불가"

  defp build_message("traffic_update", device_id, %{"traffic_in" => tin, "traffic_out" => tout}),
    do: "#{device_id} Traffic IN:#{format_bytes(tin)} OUT:#{format_bytes(tout)}"

  defp build_message("interface_change", device_id, data),
    do: "#{device_id} 인터페이스 상태 변경: #{Map.get(data, "detail", "")}"

  defp build_message(type, device_id, _),
    do: "#{device_id}: #{type}"

  defp format_bytes(bytes) when is_integer(bytes) and bytes >= 1_000_000_000,
    do: "#{Float.round(bytes / 1_000_000_000, 1)}GB"
  defp format_bytes(bytes) when is_integer(bytes) and bytes >= 1_000_000,
    do: "#{Float.round(bytes / 1_000_000, 1)}MB"
  defp format_bytes(bytes) when is_integer(bytes),
    do: "#{bytes}B"
  defp format_bytes(_), do: "N/A"

  defp parse_timestamp(nil), do: DateTime.utc_now()

  defp parse_timestamp(ts) when is_binary(ts) do
    case DateTime.from_iso8601(ts) do
      {:ok, dt, _} -> dt
      _ -> DateTime.utc_now()
    end
  end
end
