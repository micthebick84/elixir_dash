defmodule NetisDash.Collector.Ping do
  @moduledoc "ICMP ping wrapper with IP validation."

  @default_timeout 3_000

  def ping(ip, opts \\ []) do
    with :ok <- validate_ip(ip) do
      timeout = Keyword.get(opts, :timeout, @default_timeout)
      do_ping(ip, timeout)
    end
  end

  def validate_ip(ip) when is_binary(ip) do
    case :inet.parse_address(to_charlist(ip)) do
      {:ok, _} -> :ok
      {:error, _} -> {:error, :invalid_ip}
    end
  end

  def validate_ip(_), do: {:error, :invalid_ip}

  defp do_ping(ip, timeout) do
    {args, opts} = ping_args(ip, timeout)

    case System.cmd("ping", args, opts) do
      {_output, 0} -> :ok
      {_output, _} -> :timeout
    end
  rescue
    _ -> :timeout
  end

  defp ping_args(ip, timeout) do
    case :os.type() do
      {:win32, _} ->
        {["-n", "1", "-w", to_string(timeout), ip], [stderr_to_stdout: true]}

      {:unix, _} ->
        timeout_sec = max(div(timeout, 1000), 1)
        {["-c", "1", "-W", to_string(timeout_sec), ip], [stderr_to_stdout: true]}
    end
  end
end
