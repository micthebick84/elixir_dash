defmodule NetisDash.Nms do
  @moduledoc "NMS Context — device monitoring queries and aggregations."

  import Ecto.Query
  alias NetisDash.Repo
  alias NetisDash.Nms.{Device, DeviceStatus}

  # Subquery: latest device_status id per device (MariaDB-compatible)
  defp latest_status_ids do
    from ds in DeviceStatus,
      group_by: ds.device_id,
      select: %{id: max(ds.id), device_id: ds.device_id}
  end

  def get_summary do
    latest_ids = latest_status_ids()

    statuses =
      from ds in DeviceStatus,
        join: l in subquery(latest_ids), on: ds.id == l.id,
        select: ds.status

    statuses = Repo.all(statuses)

    %{
      total: length(statuses),
      normal: Enum.count(statuses, &(&1 == "normal")),
      warning: Enum.count(statuses, &(&1 == "warning")),
      critical: Enum.count(statuses, &(&1 == "critical")),
      down: Enum.count(statuses, &(&1 == "down"))
    }
  end

  def get_top_cpu(limit \\ 10) do
    latest_ids = latest_status_ids()

    from(ds in DeviceStatus,
      join: l in subquery(latest_ids), on: ds.id == l.id,
      join: d in Device, on: ds.device_id == d.id,
      select: %{device_id: d.id, name: d.name, ip_address: d.ip_address,
                cpu_usage: ds.cpu_usage, status: ds.status}
    )
    |> Repo.all()
    |> Enum.sort_by(& &1.cpu_usage, :desc)
    |> Enum.take(limit)
  end

  def get_top_memory(limit \\ 10) do
    latest_ids = latest_status_ids()

    from(ds in DeviceStatus,
      join: l in subquery(latest_ids), on: ds.id == l.id,
      join: d in Device, on: ds.device_id == d.id,
      select: %{device_id: d.id, name: d.name, ip_address: d.ip_address,
                memory_usage: ds.memory_usage, status: ds.status}
    )
    |> Repo.all()
    |> Enum.sort_by(& &1.memory_usage, :desc)
    |> Enum.take(limit)
  end

  def get_top_traffic(limit \\ 10) do
    latest_ids = latest_status_ids()

    from(ds in DeviceStatus,
      join: l in subquery(latest_ids), on: ds.id == l.id,
      join: d in Device, on: ds.device_id == d.id,
      select: %{device_id: d.id, name: d.name, ip_address: d.ip_address,
                traffic_in: ds.traffic_in, traffic_out: ds.traffic_out, status: ds.status}
    )
    |> Repo.all()
    |> Enum.sort_by(&((&1.traffic_in || 0) + (&1.traffic_out || 0)), :desc)
    |> Enum.take(limit)
  end

  def list_collectible_devices do
    Device
    |> where([d], d.collect_enabled == true)
    |> Repo.all()
  end

  def get_device(device_id) do
    case Repo.get(Device, device_id) do
      nil ->
        {:error, :not_found}

      device ->
        latest_status =
          from(ds in DeviceStatus,
            where: ds.device_id == ^device_id,
            order_by: [desc: ds.id],
            limit: 1
          )
          |> Repo.one()

        {:ok, Map.put(device, :latest_status, latest_status)}
    end
  end
end
