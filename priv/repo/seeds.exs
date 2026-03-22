alias NetisDash.Repo
alias NetisDash.Nms.{Device, DeviceStatus}
alias NetisDash.Events.Event

# 장비 데이터
devices = [
  %{id: "SW-CORE-01", name: "Core Switch 01", ip_address: "192.168.1.1", model: "Catalyst 9500", device_type: "switch"},
  %{id: "SW-CORE-02", name: "Core Switch 02", ip_address: "192.168.1.2", model: "Catalyst 9500", device_type: "switch"},
  %{id: "RT-DIST-15", name: "Distribution Router 15", ip_address: "192.168.2.15", model: "ISR 4451", device_type: "router"},
  %{id: "FW-EDGE-03", name: "Edge Firewall 03", ip_address: "10.0.1.3", model: "FortiGate 600E", device_type: "firewall"},
  %{id: "SW-ACC-22", name: "Access Switch 22", ip_address: "192.168.10.22",
    model: "Catalyst 2960", device_type: "switch", collect_enabled: false},
]

for attrs <- devices do
  %Device{} |> Device.changeset(attrs) |> Repo.insert!(on_conflict: :nothing)
end

# 장비 상태
statuses = [
  %{device_id: "SW-CORE-01", cpu_usage: 94.0, memory_usage: 68.0, status: "critical",
    traffic_in: 8_700_000_000, traffic_out: 2_100_000_000, interface_total: 48, interface_up: 44, uptime_seconds: 12_280_800},
  %{device_id: "SW-CORE-02", cpu_usage: 45.0, memory_usage: 52.0, status: "normal",
    traffic_in: 3_200_000_000, traffic_out: 1_800_000_000, interface_total: 48, interface_up: 48, uptime_seconds: 8_640_000},
  %{device_id: "RT-DIST-15", cpu_usage: 87.0, memory_usage: 78.0, status: "warning",
    traffic_in: 6_200_000_000, traffic_out: 4_100_000_000, interface_total: 24, interface_up: 24, uptime_seconds: 5_000_000},
  %{device_id: "FW-EDGE-03", cpu_usage: 72.0, memory_usage: 55.0, status: "warning",
    traffic_in: 3_100_000_000, traffic_out: 2_800_000_000, interface_total: 12, interface_up: 10, uptime_seconds: 2_500_000},
  %{device_id: "SW-ACC-22", cpu_usage: 15.0, memory_usage: 30.0, status: "down",
    interface_total: 24, interface_up: 0, uptime_seconds: 0},
]

for attrs <- statuses do
  %DeviceStatus{} |> DeviceStatus.changeset(attrs) |> Repo.insert!()
end

# 이벤트 데이터
now = DateTime.utc_now()

events = [
  %{device_id: "SW-CORE-01", type: "cpu_update", severity: "critical",
    message: "SW-CORE-01 CPU 94% 임계치 초과", data: %{"cpu_usage" => 94, "threshold" => 90},
    occurred_at: now},
  %{device_id: "RT-DIST-15", type: "cpu_update", severity: "warning",
    message: "RT-DIST-15 응답 지연 200ms", data: %{"latency" => 200},
    occurred_at: DateTime.add(now, -10, :second)},
  %{device_id: "FW-EDGE-03", type: "interface_change", severity: "info",
    message: "FW-EDGE-03 인터페이스 Gi0/2 Up", data: %{"interface" => "Gi0/2", "state" => "up"},
    occurred_at: DateTime.add(now, -20, :second)},
  %{device_id: "SW-ACC-22", type: "device_down", severity: "critical",
    message: "SW-ACC-22 통신 불가 (SNMP Timeout)", data: %{},
    occurred_at: DateTime.add(now, -30, :second)},
]

for attrs <- events do
  %Event{} |> Event.changeset(attrs) |> Repo.insert!()
end

IO.puts("Seed data inserted successfully!")
