defmodule NetisDash.Collector.SNMP.MockTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.SNMP.Mock

  test "collect/1 returns {:ok, map} with required keys" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    assert {:ok, result} = Mock.collect(device)
    assert is_float(result.cpu_usage)
    assert is_float(result.memory_usage)
    assert is_list(result.interfaces)
    assert result.cpu_usage >= 0 and result.cpu_usage <= 100
    assert result.memory_usage >= 0 and result.memory_usage <= 100
  end

  test "collect/1 returns interfaces with traffic data" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    {:ok, result} = Mock.collect(device)
    assert length(result.interfaces) > 0

    iface = hd(result.interfaces)
    assert Map.has_key?(iface, :name)
    assert Map.has_key?(iface, :traffic_in)
    assert Map.has_key?(iface, :traffic_out)
  end

  test "collect/1 produces varying values across calls" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    results = for _ <- 1..10, do: elem(Mock.collect(device), 1)
    cpu_values = Enum.map(results, & &1.cpu_usage) |> Enum.uniq()
    assert length(cpu_values) > 1
  end
end
