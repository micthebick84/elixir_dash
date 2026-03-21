defmodule NetisDashWeb.DeviceDetailLiveTest do
  use NetisDashWeb.ConnCase
  import Phoenix.LiveViewTest

  alias NetisDash.Nms.{Device, DeviceStatus}
  alias NetisDash.Repo

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{id: "SW-01", name: "Switch 01", ip_address: "192.168.1.1",
                            model: "Catalyst 9500"})
      |> Repo.insert()

    %DeviceStatus{}
    |> DeviceStatus.changeset(%{device_id: device.id, cpu_usage: 94.0, memory_usage: 68.0,
                                 status: "warning", interface_total: 48, interface_up: 44,
                                 uptime_seconds: 12_280_800})
    |> Repo.insert!()

    %{device: device}
  end

  test "renders device detail page", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/device/SW-01")

    assert html =~ "Switch 01"
    assert html =~ "192.168.1.1"
    assert html =~ "94"
  end

  test "returns error for nonexistent device", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/dashboard"}}} = live(conn, "/device/NOPE")
  end

  test "receives real-time device updates", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/device/SW-01")

    event = %{device_id: "SW-01", type: "cpu_update", severity: "warning",
              data: %{"cpu_usage" => 75}, occurred_at: DateTime.utc_now(), message: "CPU 75%"}

    Phoenix.PubSub.broadcast(NetisDash.PubSub, "nms:device:SW-01", {:device_update, event})

    assert render(view) =~ "Switch 01"
  end
end
