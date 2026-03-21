defmodule NetisDash.Nms.NmsCache do
  @moduledoc "NMS Redis cache wrapper — cache-first queries with DB fallback."

  alias NetisDash.Cache.DeviceStateStore
  alias NetisDash.Nms

  def get_summary do
    case DeviceStateStore.get_all() do
      {:ok, devices} when devices != [] ->
        %{
          total: length(devices),
          normal: Enum.count(devices, &(&1["status"] == "normal")),
          warning: Enum.count(devices, &(&1["status"] == "warning")),
          critical: Enum.count(devices, &(&1["status"] == "critical")),
          down: Enum.count(devices, &(&1["status"] == "down"))
        }

      _ ->
        Nms.get_summary()
    end
  end

  def get_device(device_id) do
    case DeviceStateStore.get(device_id) do
      {:ok, cached} when not is_nil(cached) ->
        {:ok, cached}

      _ ->
        Nms.get_device(device_id)
    end
  end
end
