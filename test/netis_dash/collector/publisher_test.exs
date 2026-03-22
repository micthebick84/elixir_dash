defmodule NetisDash.Collector.PublisherTest do
  use ExUnit.Case

  alias NetisDash.Collector.Publisher

  test "build_message/4 creates correctly formatted JSON for cpu_update" do
    msg = Publisher.build_message("SW-CORE-01", "cpu_update", "warning", %{"cpu_usage" => 85})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "cpu_update"
    assert decoded["device_id"] == "SW-CORE-01"
    assert decoded["severity"] == "warning"
    assert decoded["data"]["cpu_usage"] == 85
    assert Map.has_key?(decoded, "timestamp")
  end

  test "build_message/4 creates correctly formatted JSON for memory_update" do
    msg = Publisher.build_message("SW-CORE-01", "memory_update", "normal", %{"memory_usage" => 62})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "memory_update"
    assert decoded["data"]["memory_usage"] == 62
  end

  test "build_message/4 creates correctly formatted JSON for traffic_update" do
    msg = Publisher.build_message("SW-CORE-01", "traffic_update", "normal",
      %{"traffic_in" => 1_048_576, "traffic_out" => 524_288})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "traffic_update"
    assert decoded["data"]["traffic_in"] == 1_048_576
  end

  test "build_message/4 creates correctly formatted JSON for device_down" do
    msg = Publisher.build_message("SW-CORE-01", "device_down", "critical",
      %{"reason" => "ping_timeout", "consecutive_failures" => 3})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "device_down"
    assert decoded["severity"] == "critical"
  end
end
