defmodule NetisDashWeb.Live.Components.StatCard do
  use Phoenix.Component

  attr :label, :string, required: true
  attr :value, :integer, required: true
  attr :variant, :string, default: "default"

  def stat_card(assigns) do
    ~H"""
    <div class={"stat-card stat-card--#{@variant}"}>
      <div class="stat-card-label"><%= @label %></div>
      <div class="stat-card-value" style={"color: #{color(@variant)}"}><%= @value %></div>
    </div>
    """
  end

  defp color("success"), do: "var(--success)"
  defp color("warning"), do: "var(--warning)"
  defp color("danger"), do: "var(--danger)"
  defp color(_), do: "var(--text-primary)"
end
