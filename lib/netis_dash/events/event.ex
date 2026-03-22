defmodule NetisDash.Events.Event do
  use Ecto.Schema
  import Ecto.Changeset

  schema "events" do
    field :type, :string
    field :severity, :string
    field :message, :string
    field :data, :map
    field :occurred_at, :utc_datetime_usec

    belongs_to :device, NetisDash.Nms.Device, type: :string

    timestamps()
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [:device_id, :type, :severity, :message, :data, :occurred_at])
    |> validate_required([:type, :severity, :occurred_at])
    |> validate_inclusion(:severity, ["critical", "warning", "info", "normal"])
  end
end
