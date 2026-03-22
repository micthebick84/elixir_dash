defmodule NetisDash.Collector.PingTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.Ping

  test "validate_ip/1 accepts valid IPv4" do
    assert :ok = Ping.validate_ip("192.168.1.1")
    assert :ok = Ping.validate_ip("10.0.0.1")
  end

  test "validate_ip/1 rejects invalid IP" do
    assert {:error, :invalid_ip} = Ping.validate_ip("not-an-ip")
    assert {:error, :invalid_ip} = Ping.validate_ip("192.168.1.1; rm -rf")
    assert {:error, :invalid_ip} = Ping.validate_ip("")
  end

  test "ping/1 returns :ok for localhost" do
    assert :ok = Ping.ping("127.0.0.1")
  end

  test "ping/1 returns :timeout for unreachable IP" do
    assert :timeout = Ping.ping("192.0.2.1", timeout: 1_000)
  end

  test "ping/1 returns error for invalid IP" do
    assert {:error, :invalid_ip} = Ping.ping("not-an-ip")
  end
end
