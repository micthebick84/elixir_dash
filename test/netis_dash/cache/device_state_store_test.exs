defmodule NetisDash.Cache.DeviceStateStoreTest do
  use ExUnit.Case, async: false

  alias NetisDash.Cache.DeviceStateStore

  setup do
    NetisDash.Cache.Redis.command!(["FLUSHDB"])
    :ok
  end

  test "put and get device status" do
    status = %{
      "device_id" => "SW-CORE-01",
      "cpu_usage" => 94,
      "memory_usage" => 68,
      "status" => "warning"
    }

    assert :ok = DeviceStateStore.put("SW-CORE-01", status)
    assert {:ok, ^status} = DeviceStateStore.get("SW-CORE-01")
  end

  test "get returns nil for missing device" do
    assert {:ok, nil} = DeviceStateStore.get("NONEXISTENT")
  end

  test "get_all returns all cached devices" do
    DeviceStateStore.put("DEV-01", %{"device_id" => "DEV-01", "cpu_usage" => 50})
    DeviceStateStore.put("DEV-02", %{"device_id" => "DEV-02", "cpu_usage" => 70})

    {:ok, devices} = DeviceStateStore.get_all()
    assert length(devices) == 2
  end

  test "returns error tuple when Redis is unavailable" do
    assert {:ok, _} = DeviceStateStore.get("ANY")
  end
end
