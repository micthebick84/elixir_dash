defmodule NetisDash.Repo.Migrations.CreateDevices do
  use Ecto.Migration

  def change do
    create table(:devices, primary_key: false) do
      add :id, :string, primary_key: true
      add :name, :string, null: false
      add :ip_address, :string
      add :model, :string
      add :location, :string
      add :group_id, :string
      add :device_type, :string

      timestamps()
    end

    create index(:devices, [:device_type])
    create index(:devices, [:group_id])
  end
end
