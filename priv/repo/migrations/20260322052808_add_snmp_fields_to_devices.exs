defmodule NetisDash.Repo.Migrations.AddSnmpFieldsToDevices do
  use Ecto.Migration

  def change do
    alter table(:devices) do
      add :snmp_version, :string, size: 4, default: "2c"
      add :snmp_community, :string, size: 100, default: "public"
      add :snmp_port, :integer, default: 161
      add :collect_enabled, :boolean, default: true
    end
  end
end
