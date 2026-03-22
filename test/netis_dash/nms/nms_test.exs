defmodule NetisDash.NmsTest do
  use NetisDash.DataCase

  alias NetisDash.Nms
  alias NetisDash.Nms.{Device, DeviceStatus}

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{id: "SW-CORE-01", name: "Core Switch 01", ip_address: "192.168.1.1",
                            model: "Catalyst 9500", device_type: "switch"})
      |> Repo.insert()

    {:ok, _status} =
      %DeviceStatus{}
      |> DeviceStatus.changeset(%{device_id: device.id, cpu_usage: 94.0, memory_usage: 68.0,
                                   status: "critical", traffic_in: 8_700_000_000,
                                   traffic_out: 2_100_000_000, interface_total: 48,
                                   interface_up: 44, uptime_seconds: 12_280_800})
      |> Repo.insert()

    {:ok, device2} =
      %Device{}
      |> Device.changeset(%{id: "RT-DIST-15", name: "Distribution Router 15",
                            ip_address: "192.168.2.15", device_type: "router"})
      |> Repo.insert()

    {:ok, _status2} =
      %DeviceStatus{}
      |> DeviceStatus.changeset(%{device_id: device2.id, cpu_usage: 45.0, memory_usage: 52.0,
                                   status: "normal", interface_total: 24, interface_up: 24})
      |> Repo.insert()

    %{device: device}
  end

  test "get_summary returns device count by status" do
    summary = Nms.get_summary()
    assert summary.total == 2
    assert summary.critical == 1
    assert summary.normal == 1
  end

  test "get_top_cpu returns devices ordered by CPU usage descending" do
    top = Nms.get_top_cpu(10)
    assert length(top) == 2
    assert hd(top).cpu_usage == 94.0
  end

  test "get_top_memory returns devices ordered by memory usage descending" do
    top = Nms.get_top_memory(10)
    assert length(top) == 2
    assert hd(top).memory_usage == 68.0
  end

  test "get_top_traffic returns devices ordered by traffic descending" do
    top = Nms.get_top_traffic(10)
    assert hd(top).traffic_in == 8_700_000_000
  end

  test "get_device returns device with latest status" do
    {:ok, device} = Nms.get_device("SW-CORE-01")
    assert device.name == "Core Switch 01"
    assert device.latest_status.cpu_usage == 94.0
  end

  test "get_device returns error for nonexistent device" do
    assert {:error, :not_found} = Nms.get_device("NOPE")
  end

  test "list_collectible_devices returns only enabled devices" do
    collectible = Nms.list_collectible_devices()
    assert length(collectible) == 2

    Repo.get!(Device, "SW-CORE-01")
    |> Device.changeset(%{collect_enabled: false})
    |> Repo.update!()

    collectible = Nms.list_collectible_devices()
    assert length(collectible) == 1
    assert hd(collectible).id == "RT-DIST-15"
  end
end
