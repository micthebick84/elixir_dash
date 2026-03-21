defmodule NetisDash.Repo.Migrations.CreateDeviceStatuses do
  use Ecto.Migration

  def change do
    create table(:device_statuses) do
      add :device_id, references(:devices, type: :string, on_delete: :delete_all), null: false
      add :cpu_usage, :float
      add :memory_usage, :float
      add :traffic_in, :bigint
      add :traffic_out, :bigint
      add :status, :string, default: "normal"
      add :interface_total, :integer
      add :interface_up, :integer
      add :uptime_seconds, :bigint

      timestamps()
    end

    create index(:device_statuses, [:device_id])
    create index(:device_statuses, [:status])
    create index(:device_statuses, [:inserted_at])
  end
end
