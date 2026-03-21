defmodule NetisDash.Pipeline.EventPipeline do
  use Broadway

  alias NetisDash.Pipeline.MessageHandler
  alias NetisDash.Events.EventProcessor
  alias NetisDash.Events

  defp parse_amqp_uri(uri) do
    case :amqp_uri.parse(to_charlist(uri)) do
      {:ok, {:amqp_params_network, user, pass, vhost, host, port, _, _, _, _, _, _, _, _}} ->
        [
          username: to_string(user),
          password: to_string(pass),
          virtual_host: to_string(vhost),
          host: to_string(host),
          port: port
        ]
      _ ->
        [host: "localhost", port: 5672, username: "guest", password: "guest"]
    end
  end

  def start_link(_opts) do
    config = Application.get_env(:netis_dash, __MODULE__, [])
    rabbitmq_url = Keyword.get(config, :rabbitmq_url, "amqp://guest:guest@localhost:5672")
    queue = Keyword.get(config, :queue, "dash.events")
    connection_opts = parse_amqp_uri(rabbitmq_url)

    Broadway.start_link(__MODULE__,
      name: __MODULE__,
      producer: [
        module: {BroadwayRabbitMQ.Producer,
          queue: queue,
          connection: connection_opts,
          declare: [durable: true],
          on_failure: :reject
        },
        concurrency: 4
      ],
      processors: [
        default: [concurrency: 8]
      ],
      batchers: [
        default: [
          batch_size: 50,
          batch_timeout: 200,
          concurrency: 2
        ]
      ]
    )
  end

  @impl true
  def handle_message(_processor, message, _context) do
    with {:ok, decoded} <- MessageHandler.decode(message.data),
         {:ok, event} <- EventProcessor.process(message.data) do
        topic = MessageHandler.build_pubsub_topic(decoded)
        Phoenix.PubSub.broadcast(NetisDash.PubSub, topic, {:new_event, event})
        Phoenix.PubSub.broadcast(NetisDash.PubSub, "event:stream", {:new_event, event})

        case MessageHandler.build_device_topic(decoded) do
          nil -> :ok
          device_topic -> Phoenix.PubSub.broadcast(NetisDash.PubSub, device_topic, {:device_update, event})
        end

        Phoenix.PubSub.broadcast(NetisDash.PubSub, "nms:summary", {:summary_update, nil})

        Broadway.Message.put_batcher(message, :default)
        |> Broadway.Message.put_data(event)
    else
      {:error, _reason} ->
        Broadway.Message.failed(message, :invalid_message)
    end
  end

  @impl true
  def handle_batch(:default, messages, _batch_info, _context) do
    events_attrs =
      messages
      |> Enum.map(& &1.data)
      |> Enum.filter(&is_map/1)

    if events_attrs != [] do
      Events.insert_batch(events_attrs)
    end

    messages
  end
end
