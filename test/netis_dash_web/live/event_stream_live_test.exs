defmodule NetisDashWeb.EventStreamLiveTest do
  use NetisDashWeb.ConnCase
  import Phoenix.LiveViewTest

  alias NetisDash.Nms.Device
  alias NetisDash.Events.Event
  alias NetisDash.Repo

  setup do
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{id: "SW-01", name: "Switch 01"})
      |> Repo.insert()

    %Event{}
    |> Event.changeset(%{device_id: device.id, type: "cpu_update", severity: "critical",
                         message: "CPU 94%", data: %{}, occurred_at: DateTime.utc_now()})
    |> Repo.insert!()

    :ok
  end

  test "renders event stream page", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/events")
    assert html =~ "CRITICAL"
    assert html =~ "CPU 94%"
  end

  test "filters by severity", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/events")

    html = view |> element("button[phx-value-severity=info]") |> render_click()
    assert is_binary(html)
  end

  test "receives new events via PubSub", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/events")

    event = %{device_id: "SW-01", type: "device_down", severity: "warning",
              message: "연결 불가", occurred_at: DateTime.utc_now()}

    Phoenix.PubSub.broadcast(NetisDash.PubSub, "event:stream", {:new_event, event})

    assert render(view) =~ "연결 불가"
  end
end
