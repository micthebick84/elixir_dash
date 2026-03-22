defmodule NetisDash.Collector.SNMP.Agent do
  @moduledoc "Behaviour for SNMP collection adapters."

  @callback collect(device :: map()) ::
    {:ok, %{cpu_usage: float(), memory_usage: float(), interfaces: list(map())}} |
    {:error, term()}
end
