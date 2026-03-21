defmodule NetisDashWeb.Live.Components.TopNTable do
  use Phoenix.Component

  attr :title, :string, required: true
  attr :rows, :list, required: true
  attr :value_key, :atom, required: true
  attr :format_fn, :any, default: nil

  def top_n_table(assigns) do
    ~H"""
    <div class="top-n-panel">
      <div class="top-n-header">
        <h3><%= @title %></h3>
        <span style="color:var(--accent);font-size:11px;">실시간</span>
      </div>
      <div style="padding:6px 14px;">
        <div :for={row <- @rows} class="top-n-row">
          <span style="color:var(--text-secondary)"><%= row[:name] || row[:device_id] %></span>
          <span style={"color:#{value_color(row)}; font-weight:bold;"}>
            <%= format_value(Map.get(row, @value_key), @format_fn) %>
          </span>
        </div>
      </div>
    </div>
    """
  end

  defp format_value(nil, _), do: "N/A"
  defp format_value(val, nil) when is_float(val), do: "#{round(val)}%"
  defp format_value(val, nil) when is_integer(val) and val >= 1_000_000_000,
    do: "#{Float.round(val / 1_000_000_000, 1)} Gbps"
  defp format_value(val, nil), do: "#{val}"
  defp format_value(val, fun) when is_function(fun, 1), do: fun.(val)

  defp value_color(%{status: "critical"}), do: "var(--danger)"
  defp value_color(%{status: "warning"}), do: "var(--warning)"
  defp value_color(_), do: "var(--accent)"
end
