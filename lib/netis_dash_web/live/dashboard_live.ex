defmodule NetisDashWeb.DashboardLive do
  use NetisDashWeb, :live_view

  import NetisDashWeb.Live.Components.StatCard
  import NetisDashWeb.Live.Components.TopNTable
  import NetisDashWeb.Live.Components.EventRow

  alias NetisDash.Nms
  alias NetisDash.Events

  @topics ["nms:summary", "nms:top:cpu", "nms:top:memory", "nms:top:traffic", "event:stream", "event:critical"]

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      for topic <- @topics do
        Phoenix.PubSub.subscribe(NetisDash.PubSub, topic)
      end
    end

    socket =
      socket
      |> assign(:current_path, "/dashboard")
      |> assign(:summary, Nms.get_summary())
      |> assign(:top_cpu, Nms.get_top_cpu(10))
      |> assign(:top_memory, Nms.get_top_memory(10))
      |> assign(:top_traffic, Nms.get_top_traffic(10))
      |> assign(:recent_events, Events.list_recent(5))

    {:ok, socket}
  end

  @impl true
  def handle_info({:summary_update, _}, socket) do
    {:noreply, assign(socket, :summary, Nms.get_summary())}
  end

  def handle_info({:new_event, event}, socket) do
    recent = [event | Enum.take(socket.assigns.recent_events, 4)]

    socket =
      socket
      |> assign(:recent_events, recent)
      |> assign(:top_cpu, Nms.get_top_cpu(10))
      |> assign(:top_memory, Nms.get_top_memory(10))
      |> assign(:top_traffic, Nms.get_top_traffic(10))

    {:noreply, socket}
  end

  def handle_info({:device_update, _}, socket) do
    {:noreply, socket}
  end
end
