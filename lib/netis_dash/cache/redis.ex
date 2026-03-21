defmodule NetisDash.Cache.Redis do
  @moduledoc "Redis connection management using Redix."

  def child_spec(_opts) do
    config = Application.get_env(:netis_dash, __MODULE__, [])
    host = Keyword.get(config, :host, "localhost")
    port = Keyword.get(config, :port, 6379)

    Redix.child_spec(host: host, port: port, name: :redix)
  end

  def command(command) do
    case Redix.command(:redix, command) do
      {:ok, result} -> {:ok, result}
      {:error, _} = error -> error
    end
  end

  def command!(command) do
    Redix.command!(:redix, command)
  end
end
