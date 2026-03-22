defmodule NetisDash.Collector.DeviceWorkerTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.DeviceWorker

  describe "determine_severity/3" do
    test "cpu normal when below warning threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 50.0, thresholds) == "normal"
    end

    test "cpu warning when between warning and critical" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 85.0, thresholds) == "warning"
    end

    test "cpu critical when above critical threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 95.0, thresholds) == "critical"
    end

    test "memory normal when below threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 60.0, thresholds) == "normal"
    end

    test "memory warning" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 80.0, thresholds) == "warning"
    end

    test "memory critical" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 95.0, thresholds) == "critical"
    end
  end

  describe "build_messages/3" do
    test "builds separate messages per metric type" do
      device_id = "SW-TEST-01"
      snmp_result = %{
        cpu_usage: 85.0,
        memory_usage: 62.0,
        interfaces: [
          %{name: "Gi0/1", traffic_in: 1_000_000, traffic_out: 500_000}
        ]
      }
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}

      messages = DeviceWorker.build_messages(device_id, snmp_result, thresholds)

      assert length(messages) == 3

      cpu_msg = Enum.find(messages, &(&1.type == "cpu_update"))
      assert cpu_msg.severity == "warning"
      assert cpu_msg.data["cpu_usage"] == 85.0

      mem_msg = Enum.find(messages, &(&1.type == "memory_update"))
      assert mem_msg.severity == "normal"
      assert mem_msg.data["memory_usage"] == 62.0

      traffic_msg = Enum.find(messages, &(&1.type == "traffic_update"))
      assert traffic_msg.severity == "normal"
      assert traffic_msg.data["traffic_in"] == 1_000_000
    end
  end

  describe "build_device_down_message/2" do
    test "builds device_down message with failure count" do
      msg = DeviceWorker.build_device_down_message("SW-TEST-01", 3)

      assert msg.type == "device_down"
      assert msg.device_id == "SW-TEST-01"
      assert msg.severity == "critical"
      assert msg.data["reason"] == "ping_timeout"
      assert msg.data["consecutive_failures"] == 3
    end
  end
end
