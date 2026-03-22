defmodule NetisDash.Collector.Publisher do
  @moduledoc "Publishes collected metrics to RabbitMQ dash.events queue."
  use GenServer
  require Logger

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def publish(message) when is_binary(message) do
    GenServer.cast(__MODULE__, {:publish, message})
  end

  def build_message(device_id, type, severity, data) do
    Jason.encode!(%{
      "type" => type,
      "device_id" => device_id,
      "severity" => severity,
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "data" => data
    })
  end

  # Server callbacks

  @impl true
  def init(_opts) do
    # Read RabbitMQ config from EventPipeline (same queue for publish and consume)
    pipeline_config = Application.get_env(:netis_dash, NetisDash.Pipeline.EventPipeline, [])
    url = Keyword.get(pipeline_config, :rabbitmq_url, "amqp://guest:guest@localhost:5672")
    queue = Keyword.get(pipeline_config, :queue, "dash.events")

    state = %{url: url, queue: queue, conn: nil, chan: nil}
    {:ok, state, {:continue, :connect}}
  end

  @impl true
  def handle_continue(:connect, state) do
    {:noreply, try_connect(state)}
  end

  @impl true
  def handle_cast({:publish, _message}, %{chan: nil} = state) do
    Logger.warning("[Publisher] No AMQP channel, dropping message")
    {:noreply, state}
  end

  def handle_cast({:publish, message}, %{chan: chan, queue: queue} = state) do
    case AMQP.Basic.publish(chan, "", queue, message) do
      :ok -> :ok
      {:error, reason} ->
        Logger.warning("[Publisher] Publish failed: #{inspect(reason)}")
    end

    {:noreply, state}
  end

  @impl true
  def handle_info({:DOWN, _, :process, _pid, reason}, state) do
    Logger.warning("[Publisher] AMQP connection lost: #{inspect(reason)}")
    Process.send_after(self(), :reconnect, 5_000)
    {:noreply, %{state | conn: nil, chan: nil}}
  end

  def handle_info(:reconnect, state) do
    {:noreply, try_connect(state)}
  end

  defp try_connect(%{url: url, queue: queue} = state) do
    case AMQP.Connection.open(url) do
      {:ok, conn} ->
        Process.monitor(conn.pid)

        case AMQP.Channel.open(conn) do
          {:ok, chan} ->
            AMQP.Queue.declare(chan, queue, durable: true)
            Logger.info("[Publisher] Connected to RabbitMQ")
            %{state | conn: conn, chan: chan}

          {:error, reason} ->
            Logger.warning("[Publisher] Channel open failed: #{inspect(reason)}")
            schedule_reconnect()
            state
        end

      {:error, reason} ->
        Logger.warning("[Publisher] Connection failed: #{inspect(reason)}")
        schedule_reconnect()
        state
    end
  end

  defp schedule_reconnect do
    Process.send_after(self(), :reconnect, 5_000)
  end
end
