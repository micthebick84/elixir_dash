defmodule NetisDash.Repo.Migrations.CreateEvents do
  use Ecto.Migration

  def change do
    create table(:events) do
      add :device_id, references(:devices, type: :string, on_delete: :nilify_all)
      add :type, :string, null: false
      add :severity, :string, null: false
      add :message, :text
      add :data, :map
      add :occurred_at, :utc_datetime_usec, null: false

      timestamps()
    end

    create index(:events, [:device_id])
    create index(:events, [:severity])
    create index(:events, [:occurred_at])
    create index(:events, [:type])
  end
end
