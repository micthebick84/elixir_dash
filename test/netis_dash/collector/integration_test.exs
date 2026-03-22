defmodule NetisDash.Collector.IntegrationTest do
  use NetisDash.DataCase

  @moduletag :integration

  alias NetisDash.Nms.Device
  alias NetisDash.Collector.{Publisher, DeviceWorker}
  alias NetisDash.Collector.SNMP.Mock

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{
        id: "TEST-INT-01", name: "Integration Test Device",
        ip_address: "127.0.0.1", device_type: "switch",
        collect_enabled: true
      })
      |> Repo.insert()

    %{device: device}
  end

  test "Mock SNMP → build_messages → publish creates valid messages", %{device: device} do
    thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}

    {:ok, snmp_result} = Mock.collect(device)
    messages = DeviceWorker.build_messages(device.id, snmp_result, thresholds)

    assert length(messages) == 3
    types = Enum.map(messages, & &1.type) |> Enum.sort()
    assert types == ["cpu_update", "memory_update", "traffic_update"]

    Enum.each(messages, fn msg ->
      json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
      assert {:ok, decoded} = Jason.decode(json)
      assert decoded["device_id"] == "TEST-INT-01"
    end)
  end

  test "published message is compatible with EventProcessor", %{device: device} do
    alias NetisDash.Events.EventProcessor

    thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
    {:ok, snmp_result} = Mock.collect(device)
    messages = DeviceWorker.build_messages(device.id, snmp_result, thresholds)

    cpu_msg = Enum.find(messages, &(&1.type == "cpu_update"))
    json = Publisher.build_message(cpu_msg.device_id, cpu_msg.type, cpu_msg.severity, cpu_msg.data)

    assert {:ok, event} = EventProcessor.process(json)
    assert event.device_id == "TEST-INT-01"
    assert event.type == "cpu_update"
    assert is_binary(event.message)
  end
end
