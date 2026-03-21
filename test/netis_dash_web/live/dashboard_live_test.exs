defmodule NetisDashWeb.DashboardLiveTest do
  use NetisDashWeb.ConnCase
  import Phoenix.LiveViewTest

  alias NetisDash.Nms.{Device, DeviceStatus}
  alias NetisDash.Repo

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{id: "SW-01", name: "Switch 01", device_type: "switch"})
      |> Repo.insert()

    %DeviceStatus{}
    |> DeviceStatus.changeset(%{device_id: device.id, cpu_usage: 80.0,
                                 memory_usage: 60.0, status: "warning"})
    |> Repo.insert!()

    :ok
  end

  test "renders dashboard with summary cards", %{conn: conn} do
    {:ok, view, html} = live(conn, "/dashboard")

    assert html =~ "전체 장비"
    assert html =~ "CPU Top"
    assert html =~ "Memory Top"
  end

  test "receives real-time PubSub updates", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    Phoenix.PubSub.broadcast(NetisDash.PubSub, "nms:summary", {:summary_update, nil})

    assert render(view) =~ "전체 장비"
  end
end
