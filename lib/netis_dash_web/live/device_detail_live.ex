defmodule NetisDashWeb.DeviceDetailLive do
  use NetisDashWeb, :live_view

  alias NetisDash.Nms

  @impl true
  def mount(%{"id" => device_id}, _session, socket) do
    case Nms.get_device(device_id) do
      {:ok, device} ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(NetisDash.PubSub, "nms:device:#{device_id}")
          Phoenix.PubSub.subscribe(NetisDash.PubSub, "event:critical")
        end

        socket =
          socket
          |> assign(:current_path, "/device/#{device_id}")
          |> assign(:device, device)
          |> assign(:status, device.latest_status)

        {:ok, socket}

      {:error, :not_found} ->
        {:ok, push_navigate(socket, to: "/dashboard")}
    end
  end

  @impl true
  def handle_info({:device_update, event}, socket) do
    data = event[:data] || event.data || %{}
    status = socket.assigns.status

    updated_status =
      status
      |> maybe_update(:cpu_usage, data["cpu_usage"])
      |> maybe_update(:memory_usage, data["memory_usage"])
      |> maybe_update(:traffic_in, data["traffic_in"])
      |> maybe_update(:traffic_out, data["traffic_out"])

    timestamp = Calendar.strftime(DateTime.utc_now(), "%H:%M:%S")

    socket =
      socket
      |> assign(:status, updated_status)
      |> push_event("chart_update", %{
           cpu: updated_status.cpu_usage || 0,
           memory: updated_status.memory_usage || 0,
           timestamp: timestamp
         })

    {:noreply, socket}
  end

  def handle_info({:new_event, _}, socket), do: {:noreply, socket}

  defp maybe_update(map, _key, nil), do: map
  defp maybe_update(map, key, value), do: Map.put(map, key, value)

  defp status_color(%{status: "critical"}), do: "var(--danger)"
  defp status_color(%{status: "warning"}), do: "var(--warning)"
  defp status_color(%{status: "normal"}), do: "var(--success)"
  defp status_color(_), do: "var(--text-muted)"

  defp status_label(%{status: s}) when is_binary(s), do: String.upcase(s)
  defp status_label(_), do: "UNKNOWN"

  defp gauge_color(val) when is_number(val) and val >= 90, do: "var(--danger)"
  defp gauge_color(val) when is_number(val) and val >= 70, do: "var(--warning)"
  defp gauge_color(_), do: "var(--success)"

  defp round_val(nil), do: 0
  defp round_val(val) when is_float(val), do: round(val)
  defp round_val(val), do: val

  defp format_uptime(nil), do: "N/A"
  defp format_uptime(seconds) when is_integer(seconds) do
    days = div(seconds, 86400)
    hours = div(rem(seconds, 86400), 3600)
    minutes = div(rem(seconds, 3600), 60)
    "#{days}d #{hours}h #{minutes}m"
  end
  defp format_uptime(_), do: "N/A"
end
