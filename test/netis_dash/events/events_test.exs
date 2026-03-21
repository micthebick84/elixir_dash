defmodule NetisDash.EventsTest do
  use NetisDash.DataCase

  alias NetisDash.Events
  alias NetisDash.Events.Event
  alias NetisDash.Nms.Device

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{id: "SW-CORE-01", name: "Core Switch 01"})
      |> Repo.insert()

    now = DateTime.utc_now()

    events_data = [
      %{device_id: device.id, type: "cpu_update", severity: "critical",
        message: "CPU 94% 임계치 초과", data: %{"cpu_usage" => 94}, occurred_at: now},
      %{device_id: device.id, type: "interface_change", severity: "info",
        message: "Gi0/2 Up", data: %{}, occurred_at: DateTime.add(now, -10, :second)},
      %{device_id: device.id, type: "device_down", severity: "warning",
        message: "응답 지연", data: %{}, occurred_at: DateTime.add(now, -20, :second)}
    ]

    for attrs <- events_data do
      %Event{} |> Event.changeset(attrs) |> Repo.insert!()
    end

    :ok
  end

  test "list_recent returns events ordered by occurred_at desc" do
    events = Events.list_recent(10)
    assert length(events) == 3
    assert hd(events).severity == "critical"
  end

  test "list_recent with severity filter" do
    events = Events.list_recent(10, severity: "critical")
    assert length(events) == 1
    assert hd(events).type == "cpu_update"
  end

  test "insert_batch inserts multiple events" do
    batch = [
      %{device_id: "SW-CORE-01", type: "cpu_update", severity: "info",
        message: "CPU 정상", data: %{}, occurred_at: DateTime.utc_now()}
    ]

    assert {:ok, 1} = Events.insert_batch(batch)
  end
end
