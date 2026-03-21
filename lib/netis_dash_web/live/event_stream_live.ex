defmodule NetisDashWeb.EventStreamLive do
  use NetisDashWeb, :live_view

  import NetisDashWeb.Live.Components.EventRow

  alias NetisDash.Events

  @max_events 100

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(NetisDash.PubSub, "event:stream")
      Phoenix.PubSub.subscribe(NetisDash.PubSub, "event:critical")
    end

    socket =
      socket
      |> assign(:current_path, "/events")
      |> assign(:events, Events.list_recent(@max_events))
      |> assign(:severity_filter, nil)
      |> assign(:search_query, "")

    {:ok, socket}
  end

  @impl true
  def handle_info({:new_event, event}, socket) do
    events = [event | Enum.take(socket.assigns.events, @max_events - 1)]
    {:noreply, assign(socket, :events, events)}
  end

  @impl true
  def handle_event("filter_severity", %{"severity" => severity}, socket) do
    filter = if socket.assigns.severity_filter == severity, do: nil, else: severity
    {:noreply, assign(socket, :severity_filter, filter)}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply, assign(socket, :search_query, query)}
  end

  def filtered_events(events, nil, ""), do: events
  def filtered_events(events, severity, "") when is_binary(severity) do
    Enum.filter(events, fn e ->
      get_field(e, :severity) == severity
    end)
  end
  def filtered_events(events, severity, query) do
    events
    |> filtered_events(severity, "")
    |> Enum.filter(fn e ->
      q = String.downcase(query)
      msg = get_field(e, :message) || ""
      dev = get_field(e, :device_id) || ""
      String.contains?(String.downcase(msg), q) ||
        String.contains?(String.downcase(dev), q)
    end)
  end

  defp get_field(%{} = map, key) when is_atom(key) do
    Map.get(map, key) || Map.get(map, to_string(key))
  end
end
