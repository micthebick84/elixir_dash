defmodule NetisDashWeb.Live.Components.EventRow do
  use Phoenix.Component

  attr :event, :map, required: true

  def event_row(assigns) do
    ~H"""
    <div class={"event-row #{if Map.get(@event, :severity) == "critical", do: "event-row--critical"}"}>
      <span class={"severity-badge severity--#{Map.get(@event, :severity)}"}>
        <%= String.upcase(Map.get(@event, :severity) || "") %>
      </span>
      <span style="color:var(--text-muted);width:100px;">
        <%= format_time(Map.get(@event, :occurred_at)) %>
      </span>
      <span style="color:var(--text-secondary);width:120px;">
        <%= Map.get(@event, :device_id) %>
      </span>
      <span style="flex:1;color:var(--text-secondary);">
        <%= Map.get(@event, :message) %>
      </span>
    </div>
    """
  end

  defp format_time(%DateTime{} = dt), do: Calendar.strftime(dt, "%H:%M:%S")
  defp format_time(%NaiveDateTime{} = dt), do: Calendar.strftime(dt, "%H:%M:%S")
  defp format_time(_), do: ""
end
