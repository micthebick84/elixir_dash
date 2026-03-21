defmodule NetisDash.Nms.Device do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, autogenerate: false}

  schema "devices" do
    field :name, :string
    field :ip_address, :string
    field :model, :string
    field :location, :string
    field :group_id, :string
    field :device_type, :string

    has_many :statuses, NetisDash.Nms.DeviceStatus
    has_many :events, NetisDash.Events.Event

    timestamps()
  end

  def changeset(device, attrs) do
    device
    |> cast(attrs, [:id, :name, :ip_address, :model, :location, :group_id, :device_type])
    |> validate_required([:id, :name])
  end
end
