defmodule NetisDash.Pipeline.MessageHandler do
  @moduledoc "Decodes and routes RabbitMQ messages."

  def decode(raw) when is_binary(raw) do
    Jason.decode(raw)
  end

  def route(_message), do: :default

  def build_pubsub_topic(%{"type" => "cpu_update"}), do: "nms:top:cpu"
  def build_pubsub_topic(%{"type" => "memory_update"}), do: "nms:top:memory"
  def build_pubsub_topic(%{"type" => "traffic_update"}), do: "nms:top:traffic"

  def build_pubsub_topic(%{"severity" => "critical"}), do: "event:critical"

  def build_pubsub_topic(%{"type" => type}) when type in ["device_down", "device_up"],
    do: "event:stream"

  def build_pubsub_topic(_), do: "event:stream"

  def build_device_topic(%{"device_id" => device_id}), do: "nms:device:#{device_id}"
  def build_device_topic(_), do: nil
end
