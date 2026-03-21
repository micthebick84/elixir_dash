defmodule NetisDash.Pipeline.MessageHandlerTest do
  use ExUnit.Case, async: true

  alias NetisDash.Pipeline.MessageHandler

  test "decode valid JSON message" do
    json = ~s({"type":"cpu_update","device_id":"SW-01","timestamp":"2026-03-21T10:00:00Z","data":{"cpu_usage":90},"severity":"critical"})

    assert {:ok, decoded} = MessageHandler.decode(json)
    assert decoded["type"] == "cpu_update"
    assert decoded["device_id"] == "SW-01"
  end

  test "decode invalid JSON returns error" do
    assert {:error, _} = MessageHandler.decode("not json")
  end

  test "route returns correct batcher based on message type" do
    assert :default = MessageHandler.route(%{"type" => "cpu_update"})
  end

  test "build_pubsub_topic maps event type to topic" do
    assert "nms:top:cpu" = MessageHandler.build_pubsub_topic(%{"type" => "cpu_update"})
    assert "nms:top:memory" = MessageHandler.build_pubsub_topic(%{"type" => "memory_update"})
    assert "event:critical" = MessageHandler.build_pubsub_topic(%{"type" => "device_down", "severity" => "critical"})
    assert "event:stream" = MessageHandler.build_pubsub_topic(%{"type" => "interface_change", "severity" => "info"})
  end
end
