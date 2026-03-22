defmodule NetisDash.Collector.SNMP.Mock do
  @moduledoc "Mock SNMP adapter for development and testing."
  @behaviour NetisDash.Collector.SNMP.Agent

  @impl true
  def collect(_device) do
    {:ok,
     %{
       cpu_usage: random_float(5.0, 95.0),
       memory_usage: random_float(10.0, 90.0),
       interfaces: [
         %{name: "Gi0/1", traffic_in: :rand.uniform(10_000_000_000), traffic_out: :rand.uniform(5_000_000_000)},
         %{name: "Gi0/2", traffic_in: :rand.uniform(8_000_000_000), traffic_out: :rand.uniform(4_000_000_000)}
       ]
     }}
  end

  defp random_float(min, max) do
    Float.round(min + :rand.uniform() * (max - min), 1)
  end
end
