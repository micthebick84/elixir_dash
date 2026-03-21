defmodule NetisDash.Nms.DeviceStatus do
  use Ecto.Schema
  import Ecto.Changeset

  schema "device_statuses" do
    field :cpu_usage, :float
    field :memory_usage, :float
    field :traffic_in, :integer
    field :traffic_out, :integer
    field :status, :string, default: "normal"
    field :interface_total, :integer
    field :interface_up, :integer
    field :uptime_seconds, :integer

    belongs_to :device, NetisDash.Nms.Device, type: :string

    timestamps()
  end

  def changeset(device_status, attrs) do
    device_status
    |> cast(attrs, [:device_id, :cpu_usage, :memory_usage, :traffic_in, :traffic_out,
                     :status, :interface_total, :interface_up, :uptime_seconds])
    |> validate_required([:device_id])
    |> validate_inclusion(:status, ["normal", "warning", "critical", "down"])
  end
end
