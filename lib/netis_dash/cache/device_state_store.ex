defmodule NetisDash.Cache.DeviceStateStore do
  @moduledoc "Redis-based store for latest device status."

  alias NetisDash.Cache.Redis

  @prefix "device_status:"
  @index_key "device_status:index"

  def put(device_id, status) when is_binary(device_id) and is_map(status) do
    json = Jason.encode!(status)
    key = @prefix <> device_id

    with {:ok, _} <- Redis.command(["SET", key, json]),
         {:ok, _} <- Redis.command(["SADD", @index_key, device_id]) do
      :ok
    end
  end

  def get(device_id) when is_binary(device_id) do
    key = @prefix <> device_id

    case Redis.command(["GET", key]) do
      {:ok, nil} -> {:ok, nil}
      {:ok, json} -> {:ok, Jason.decode!(json)}
      {:error, _} = error -> error
    end
  end

  def get_all do
    case Redis.command(["SMEMBERS", @index_key]) do
      {:ok, []} ->
        {:ok, []}

      {:ok, device_ids} ->
        keys = Enum.map(device_ids, &(@prefix <> &1))

        case Redis.command(["MGET" | keys]) do
          {:ok, values} ->
            devices =
              values
              |> Enum.reject(&is_nil/1)
              |> Enum.map(&Jason.decode!/1)

            {:ok, devices}

          {:error, _} = error ->
            error
        end

      {:error, _} = error ->
        error
    end
  end
end
