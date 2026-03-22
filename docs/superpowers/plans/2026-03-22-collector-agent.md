# Collector Agent Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** netis_dash 프로젝트 내에 SNMP 폴링 + ICMP ping 수집 에이전트를 구현하여, 장비 메트릭을 RabbitMQ로 발행하고 기존 Broadway 파이프라인과 연동한다.

**Architecture:** GenServer-per-device 패턴. Collector.Supervisor(:rest_for_one) 아래 Registry, DynamicSupervisor, Publisher, Manager를 배치. 각 DeviceWorker가 60초마다 ping + SNMP Mock 폴링 후 RabbitMQ에 메트릭별 개별 메시지 발행. 기존 EventPipeline이 소비하여 Redis/DB/PubSub/LiveView로 전달.

**Tech Stack:** Elixir/OTP (GenServer, DynamicSupervisor, Registry), AMQP 4.x (이미 전이 의존성), Phoenix PubSub, Ecto/MariaDB

**Spec:** `docs/superpowers/specs/2026-03-22-collector-agent-design.md`

---

## File Structure

### New Files

| File | Responsibility |
|------|---------------|
| `lib/netis_dash/collector/supervisor.ex` | Top-level Supervisor (:rest_for_one) — Registry, WorkerSupervisor, Publisher, Manager 시작 |
| `lib/netis_dash/collector/manager.ex` | DB에서 장비 목록 조회, Worker 생성/제거, 5분 동기화 |
| `lib/netis_dash/collector/worker_supervisor.ex` | DynamicSupervisor — DeviceWorker 감독 |
| `lib/netis_dash/collector/device_worker.ex` | 장비별 GenServer — ping + SNMP 폴링 + 메시지 발행 |
| `lib/netis_dash/collector/publisher.ex` | AMQP 연결/채널 관리, dash.events 큐에 JSON 발행 |
| `lib/netis_dash/collector/ping.ex` | ICMP ping 래핑 (IP 검증 포함) |
| `lib/netis_dash/collector/snmp/agent.ex` | SNMP Behaviour 정의 |
| `lib/netis_dash/collector/snmp/mock.ex` | Mock SNMP 시뮬레이터 |
| `priv/repo/migrations/*_add_snmp_fields_to_devices.exs` | devices 테이블 SNMP 컬럼 추가 |
| `test/netis_dash/collector/ping_test.exs` | Ping 모듈 테스트 |
| `test/netis_dash/collector/snmp/mock_test.exs` | Mock SNMP 테스트 |
| `test/netis_dash/collector/publisher_test.exs` | Publisher 테스트 |
| `test/netis_dash/collector/device_worker_test.exs` | DeviceWorker 테스트 |
| `test/netis_dash/collector/manager_test.exs` | Manager 테스트 |

### Modified Files

| File | Change |
|------|--------|
| `lib/netis_dash/nms/device.ex` | snmp_version, snmp_community, snmp_port, collect_enabled 필드 추가 |
| `lib/netis_dash/nms/nms.ex` | `list_collectible_devices/0` 함수 추가 |
| `lib/netis_dash/application.ex` | Collector.Supervisor를 children에 추가 (enabled 토글) |
| `lib/netis_dash/events/event_processor.ex` | `traffic_update` build_message 절 추가 |
| `lib/netis_dash/events/event.ex` | severity 검증에 "normal" 추가 |
| `config/config.exs` | Collector 설정 추가 |
| `config/dev.exs` | snmp_adapter Mock 설정 |
| `config/test.exs` | Collector 비활성화 + snmp_adapter Mock 설정 |
| `config/prod.exs` | snmp_adapter 설정 (Phase 2까지 Mock) |
| `priv/repo/seeds.exs` | 장비 seed에 SNMP 필드 추가 |

> **Note:** `config/runtime.exs`는 수정하지 않음. Publisher가 기존 EventPipeline의 RabbitMQ 설정을 직접 읽음.

---

## Task 0: DB 마이그레이션 + Device 스키마

**Files:**
- Create: `priv/repo/migrations/*_add_snmp_fields_to_devices.exs`
- Modify: `lib/netis_dash/nms/device.ex`
- Modify: `lib/netis_dash/nms/nms.ex`
- Modify: `priv/repo/seeds.exs`
- Test: `test/netis_dash/nms/nms_test.exs`

- [ ] **Step 1: 마이그레이션 생성**

```bash
cd netis_dash && mix ecto.gen.migration add_snmp_fields_to_devices
```

- [ ] **Step 2: 마이그레이션 코드 작성**

```elixir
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
```

- [ ] **Step 3: Device 스키마 업데이트**

`lib/netis_dash/nms/device.ex`에 필드 추가:

```elixir
schema "devices" do
  field :name, :string
  field :ip_address, :string
  field :model, :string
  field :location, :string
  field :group_id, :string
  field :device_type, :string
  field :snmp_version, :string, default: "2c"
  field :snmp_community, :string, default: "public"
  field :snmp_port, :integer, default: 161
  field :collect_enabled, :boolean, default: true

  has_many :statuses, NetisDash.Nms.DeviceStatus
  has_many :events, NetisDash.Events.Event

  timestamps()
end

def changeset(device, attrs) do
  device
  |> cast(attrs, [:id, :name, :ip_address, :model, :location, :group_id, :device_type,
                   :snmp_version, :snmp_community, :snmp_port, :collect_enabled])
  |> validate_required([:id, :name])
end
```

- [ ] **Step 4: Nms 컨텍스트에 list_collectible_devices/0 추가**

`lib/netis_dash/nms/nms.ex`에 추가:

```elixir
def list_collectible_devices do
  Device
  |> where([d], d.collect_enabled == true)
  |> Repo.all()
end
```

- [ ] **Step 5: 테스트 작성 — list_collectible_devices**

`test/netis_dash/nms/nms_test.exs`에 추가:

```elixir
test "list_collectible_devices returns only enabled devices" do
  # setup에서 만든 SW-CORE-01, RT-DIST-15는 기본 collect_enabled=true
  collectible = Nms.list_collectible_devices()
  assert length(collectible) == 2

  # 하나를 비활성화
  Repo.get!(Device, "SW-CORE-01")
  |> Device.changeset(%{collect_enabled: false})
  |> Repo.update!()

  collectible = Nms.list_collectible_devices()
  assert length(collectible) == 1
  assert hd(collectible).id == "RT-DIST-15"
end
```

- [ ] **Step 6: 마이그레이션 실행 + 테스트**

```bash
mix ecto.migrate
mix test test/netis_dash/nms/nms_test.exs --trace
```

Expected: 모든 테스트 PASS

- [ ] **Step 7: Event 스키마 severity 검증에 "normal" 추가**

`lib/netis_dash/events/event.ex`의 `changeset/2`에서 severity 허용값 수정:

```elixir
|> validate_inclusion(:severity, ["critical", "warning", "info", "normal"])
```

Collector가 정상 메트릭에 `"normal"` severity를 사용하므로, 기존 `"info"` 외에 `"normal"`도 허용해야 합니다.

- [ ] **Step 8: seed 데이터 업데이트**

`priv/repo/seeds.exs`의 devices 목록에 SNMP 필드 추가 (기본값 사용하므로 변경 최소):

```elixir
# 기존 seed에서 SW-ACC-22만 collect_enabled: false로 설정 (down 상태이므로)
%{id: "SW-ACC-22", name: "Access Switch 22", ip_address: "192.168.10.22",
  model: "Catalyst 2960", device_type: "switch", collect_enabled: false}
```

- [ ] **Step 9: 커밋**

```bash
git add priv/repo/migrations/ lib/netis_dash/nms/device.ex lib/netis_dash/nms/nms.ex lib/netis_dash/events/event.ex test/netis_dash/nms/nms_test.exs priv/repo/seeds.exs
git commit -m "feat: add SNMP fields to devices, allow 'normal' severity, list_collectible_devices"
```

---

## Task 1: 설정 추가 (config)

**Files:**
- Modify: `config/config.exs`
- Modify: `config/dev.exs`
- Modify: `config/test.exs`
- Modify: `config/prod.exs`

- [ ] **Step 1: config/config.exs에 Collector 기본 설정 추가**

파일 끝 `import_config` 바로 위에 추가:

```elixir
# Collector Agent configuration
config :netis_dash, NetisDash.Collector,
  enabled: true,
  poll_interval: 60_000,
  sync_interval: 300_000,
  ping_timeout: 3_000,
  snmp_timeout: 5_000,
  max_consecutive_failures: 3,
  thresholds: %{
    cpu: %{warning: 70, critical: 90},
    memory: %{warning: 75, critical: 90}
  }
```

- [ ] **Step 2: config/dev.exs에 Mock 어댑터 설정**

파일 끝에 추가:

```elixir
# Use Mock SNMP adapter in development
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock
```

- [ ] **Step 3: config/test.exs에 Collector 비활성화 + Mock 설정**

기존 `EventPipeline enabled: false` 아래에 추가:

```elixir
# Disable Collector in test environment
config :netis_dash, NetisDash.Collector, enabled: false
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock
```

- [ ] **Step 4: config/prod.exs에 SNMP 어댑터 설정**

`config/prod.exs` 파일에 추가 (Phase 2까지는 Mock 사용):

```elixir
# SNMP adapter — switch to Real when physical devices are available
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock
```

- [ ] **Step 5: 컴파일 확인**

> **Note:** Publisher는 기존 EventPipeline과 동일한 RabbitMQ URL/Queue를 사용합니다.
> `runtime.exs`의 EventPipeline 설정을 Publisher에서 직접 읽으므로 별도 runtime 설정 불필요.

```bash
mix compile --warnings-as-errors
```

Expected: 경고 없이 컴파일 성공

- [ ] **Step 6: 커밋**

```bash
git add config/config.exs config/dev.exs config/test.exs config/prod.exs
git commit -m "feat: add Collector Agent configuration"
```

---

## Task 2: SNMP Behaviour + Mock 구현

**Files:**
- Create: `lib/netis_dash/collector/snmp/agent.ex`
- Create: `lib/netis_dash/collector/snmp/mock.ex`
- Create: `test/netis_dash/collector/snmp/mock_test.exs`

- [ ] **Step 1: 테스트 먼저 작성**

```elixir
# test/netis_dash/collector/snmp/mock_test.exs
defmodule NetisDash.Collector.SNMP.MockTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.SNMP.Mock

  test "collect/1 returns {:ok, map} with required keys" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    assert {:ok, result} = Mock.collect(device)
    assert is_float(result.cpu_usage)
    assert is_float(result.memory_usage)
    assert is_list(result.interfaces)
    assert result.cpu_usage >= 0 and result.cpu_usage <= 100
    assert result.memory_usage >= 0 and result.memory_usage <= 100
  end

  test "collect/1 returns interfaces with traffic data" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    {:ok, result} = Mock.collect(device)
    assert length(result.interfaces) > 0

    iface = hd(result.interfaces)
    assert Map.has_key?(iface, :name)
    assert Map.has_key?(iface, :traffic_in)
    assert Map.has_key?(iface, :traffic_out)
  end

  test "collect/1 produces varying values across calls" do
    device = %{id: "SW-TEST-01", ip_address: "192.168.1.1",
               snmp_community: "public", snmp_version: "2c", snmp_port: 161}

    results = for _ <- 1..10, do: elem(Mock.collect(device), 1)
    cpu_values = Enum.map(results, & &1.cpu_usage) |> Enum.uniq()
    # 10회 중 최소 2개 이상 다른 값이 있어야 함
    assert length(cpu_values) > 1
  end
end
```

- [ ] **Step 2: 테스트 실행 — 실패 확인**

```bash
mix test test/netis_dash/collector/snmp/mock_test.exs --trace
```

Expected: FAIL (모듈 미존재)

- [ ] **Step 3: SNMP Behaviour 작성**

```elixir
# lib/netis_dash/collector/snmp/agent.ex
defmodule NetisDash.Collector.SNMP.Agent do
  @moduledoc "Behaviour for SNMP collection adapters."

  @callback collect(device :: map()) ::
    {:ok, %{cpu_usage: float(), memory_usage: float(), interfaces: list(map())}} |
    {:error, term()}
end
```

- [ ] **Step 4: Mock 구현 작성**

```elixir
# lib/netis_dash/collector/snmp/mock.ex
defmodule NetisDash.Collector.SNMP.Mock do
  @moduledoc "Mock SNMP adapter for development and testing."
  @behaviour NetisDash.Collector.SNMP.Agent

  @impl true
  def collect(_device) do
    {:ok,
     %{
       cpu_usage: random_float(5.0, 95.0),
       memory_usage: random_float(10.0, 90.0),
       interfaces: [
         %{name: "Gi0/1", traffic_in: :rand.uniform(10_000_000_000), traffic_out: :rand.uniform(5_000_000_000)},
         %{name: "Gi0/2", traffic_in: :rand.uniform(8_000_000_000), traffic_out: :rand.uniform(4_000_000_000)}
       ]
     }}
  end

  defp random_float(min, max) do
    Float.round(min + :rand.uniform() * (max - min), 1)
  end
end
```

- [ ] **Step 5: 테스트 실행 — 통과 확인**

```bash
mix test test/netis_dash/collector/snmp/mock_test.exs --trace
```

Expected: 3 tests, 0 failures

- [ ] **Step 6: 커밋**

```bash
git add lib/netis_dash/collector/snmp/ test/netis_dash/collector/snmp/
git commit -m "feat: add SNMP Behaviour and Mock adapter"
```

---

## Task 3: Ping 모듈

**Files:**
- Create: `lib/netis_dash/collector/ping.ex`
- Create: `test/netis_dash/collector/ping_test.exs`

- [ ] **Step 1: 테스트 작성**

```elixir
# test/netis_dash/collector/ping_test.exs
defmodule NetisDash.Collector.PingTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.Ping

  test "validate_ip/1 accepts valid IPv4" do
    assert :ok = Ping.validate_ip("192.168.1.1")
    assert :ok = Ping.validate_ip("10.0.0.1")
  end

  test "validate_ip/1 rejects invalid IP" do
    assert {:error, :invalid_ip} = Ping.validate_ip("not-an-ip")
    assert {:error, :invalid_ip} = Ping.validate_ip("192.168.1.1; rm -rf")
    assert {:error, :invalid_ip} = Ping.validate_ip("")
  end

  test "ping/1 returns :ok for localhost" do
    assert :ok = Ping.ping("127.0.0.1")
  end

  test "ping/1 returns :timeout for unreachable IP" do
    # RFC 5737: 192.0.2.0/24 is TEST-NET, should be unreachable
    assert :timeout = Ping.ping("192.0.2.1", timeout: 1_000)
  end

  test "ping/1 returns error for invalid IP" do
    assert {:error, :invalid_ip} = Ping.ping("not-an-ip")
  end
end
```

- [ ] **Step 2: 테스트 실행 — 실패 확인**

```bash
mix test test/netis_dash/collector/ping_test.exs --trace
```

Expected: FAIL

- [ ] **Step 3: Ping 모듈 구현**

```elixir
# lib/netis_dash/collector/ping.ex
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
```

- [ ] **Step 4: 테스트 실행 — 통과 확인**

```bash
mix test test/netis_dash/collector/ping_test.exs --trace
```

Expected: 5 tests, 0 failures (unreachable IP 테스트는 타임아웃으로 느릴 수 있음)

- [ ] **Step 5: 커밋**

```bash
git add lib/netis_dash/collector/ping.ex test/netis_dash/collector/ping_test.exs
git commit -m "feat: add Ping module with IP validation"
```

---

## Task 4: Publisher (RabbitMQ 발행)

**Files:**
- Create: `lib/netis_dash/collector/publisher.ex`
- Create: `test/netis_dash/collector/publisher_test.exs`

- [ ] **Step 1: 테스트 작성**

```elixir
# test/netis_dash/collector/publisher_test.exs
defmodule NetisDash.Collector.PublisherTest do
  use ExUnit.Case

  alias NetisDash.Collector.Publisher

  test "build_message/4 creates correctly formatted JSON for cpu_update" do
    msg = Publisher.build_message("SW-CORE-01", "cpu_update", "warning", %{"cpu_usage" => 85})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "cpu_update"
    assert decoded["device_id"] == "SW-CORE-01"
    assert decoded["severity"] == "warning"
    assert decoded["data"]["cpu_usage"] == 85
    assert Map.has_key?(decoded, "timestamp")
  end

  test "build_message/4 creates correctly formatted JSON for memory_update" do
    msg = Publisher.build_message("SW-CORE-01", "memory_update", "normal", %{"memory_usage" => 62})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "memory_update"
    assert decoded["data"]["memory_usage"] == 62
  end

  test "build_message/4 creates correctly formatted JSON for traffic_update" do
    msg = Publisher.build_message("SW-CORE-01", "traffic_update", "normal",
      %{"traffic_in" => 1_048_576, "traffic_out" => 524_288})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "traffic_update"
    assert decoded["data"]["traffic_in"] == 1_048_576
  end

  test "build_message/4 creates correctly formatted JSON for device_down" do
    msg = Publisher.build_message("SW-CORE-01", "device_down", "critical",
      %{"reason" => "ping_timeout", "consecutive_failures" => 3})
    decoded = Jason.decode!(msg)

    assert decoded["type"] == "device_down"
    assert decoded["severity"] == "critical"
  end
end
```

- [ ] **Step 2: 테스트 실행 — 실패 확인**

```bash
mix test test/netis_dash/collector/publisher_test.exs --trace
```

Expected: FAIL

- [ ] **Step 3: Publisher GenServer 구현**

```elixir
# lib/netis_dash/collector/publisher.ex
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
  def handle_cast({:publish, message}, %{chan: nil} = state) do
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
```

- [ ] **Step 4: 테스트 실행 — 통과 확인**

```bash
mix test test/netis_dash/collector/publisher_test.exs --trace
```

Expected: 4 tests, 0 failures (build_message는 순수 함수이므로 AMQP 연결 불필요)

- [ ] **Step 5: 커밋**

```bash
git add lib/netis_dash/collector/publisher.ex test/netis_dash/collector/publisher_test.exs
git commit -m "feat: add Collector Publisher with AMQP connection management"
```

---

## Task 5: DeviceWorker (장비별 수집 GenServer)

**Files:**
- Create: `lib/netis_dash/collector/device_worker.ex`
- Create: `test/netis_dash/collector/device_worker_test.exs`

- [ ] **Step 1: 테스트 작성**

```elixir
# test/netis_dash/collector/device_worker_test.exs
defmodule NetisDash.Collector.DeviceWorkerTest do
  use ExUnit.Case, async: true

  alias NetisDash.Collector.DeviceWorker

  describe "determine_severity/2" do
    test "cpu normal when below warning threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 50.0, thresholds) == "normal"
    end

    test "cpu warning when between warning and critical" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 85.0, thresholds) == "warning"
    end

    test "cpu critical when above critical threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:cpu, 95.0, thresholds) == "critical"
    end

    test "memory normal when below threshold" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 60.0, thresholds) == "normal"
    end

    test "memory warning" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 80.0, thresholds) == "warning"
    end

    test "memory critical" do
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
      assert DeviceWorker.determine_severity(:memory, 95.0, thresholds) == "critical"
    end
  end

  describe "build_messages/3" do
    test "builds separate messages per metric type" do
      device_id = "SW-TEST-01"
      snmp_result = %{
        cpu_usage: 85.0,
        memory_usage: 62.0,
        interfaces: [
          %{name: "Gi0/1", traffic_in: 1_000_000, traffic_out: 500_000}
        ]
      }
      thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}

      messages = DeviceWorker.build_messages(device_id, snmp_result, thresholds)

      assert length(messages) == 3

      cpu_msg = Enum.find(messages, &(&1.type == "cpu_update"))
      assert cpu_msg.severity == "warning"
      assert cpu_msg.data["cpu_usage"] == 85.0

      mem_msg = Enum.find(messages, &(&1.type == "memory_update"))
      assert mem_msg.severity == "normal"
      assert mem_msg.data["memory_usage"] == 62.0

      traffic_msg = Enum.find(messages, &(&1.type == "traffic_update"))
      assert traffic_msg.severity == "normal"
      assert traffic_msg.data["traffic_in"] == 1_000_000
    end
  end

  describe "build_device_down_message/2" do
    test "builds device_down message with failure count" do
      msg = DeviceWorker.build_device_down_message("SW-TEST-01", 3)

      assert msg.type == "device_down"
      assert msg.device_id == "SW-TEST-01"
      assert msg.severity == "critical"
      assert msg.data["reason"] == "ping_timeout"
      assert msg.data["consecutive_failures"] == 3
    end
  end
end
```

- [ ] **Step 2: 테스트 실행 — 실패 확인**

```bash
mix test test/netis_dash/collector/device_worker_test.exs --trace
```

Expected: FAIL

- [ ] **Step 3: DeviceWorker 구현**

```elixir
# lib/netis_dash/collector/device_worker.ex
defmodule NetisDash.Collector.DeviceWorker do
  @moduledoc "Per-device collection GenServer. Runs ICMP ping + SNMP polling on a timer."
  use GenServer
  require Logger

  alias NetisDash.Collector.{Ping, Publisher}

  def child_spec({device, opts}) do
    %{
      id: {__MODULE__, device.id},
      start: {__MODULE__, :start_link, [device, opts]},
      restart: :transient
    }
  end

  def start_link(device, opts \\ []) do
    name = {:via, Registry, {NetisDash.Collector.Registry, {:collector, device.id}}}
    GenServer.start_link(__MODULE__, {device, opts}, name: name)
  end

  # Public API for testing

  def determine_severity(metric, value, thresholds) do
    threshold = Map.get(thresholds, metric, %{warning: 70, critical: 90})

    cond do
      value >= threshold.critical -> "critical"
      value >= threshold.warning -> "warning"
      true -> "normal"
    end
  end

  def build_device_down_message(device_id, failures) do
    %{
      type: "device_down",
      device_id: device_id,
      severity: "critical",
      data: %{"reason" => "ping_timeout", "consecutive_failures" => failures}
    }
  end

  def build_messages(device_id, snmp_result, thresholds) do
    total_in = snmp_result.interfaces |> Enum.map(& &1.traffic_in) |> Enum.sum()
    total_out = snmp_result.interfaces |> Enum.map(& &1.traffic_out) |> Enum.sum()

    [
      %{
        type: "cpu_update",
        device_id: device_id,
        severity: determine_severity(:cpu, snmp_result.cpu_usage, thresholds),
        data: %{"cpu_usage" => snmp_result.cpu_usage}
      },
      %{
        type: "memory_update",
        device_id: device_id,
        severity: determine_severity(:memory, snmp_result.memory_usage, thresholds),
        data: %{"memory_usage" => snmp_result.memory_usage}
      },
      %{
        type: "traffic_update",
        device_id: device_id,
        severity: "normal",
        data: %{"traffic_in" => total_in, "traffic_out" => total_out}
      }
    ]
  end

  # Server callbacks

  @impl true
  def init({device, opts}) do
    config = Application.get_env(:netis_dash, NetisDash.Collector, [])
    poll_interval = Keyword.get(config, :poll_interval, 60_000)
    thresholds = Keyword.get(config, :thresholds, %{
      cpu: %{warning: 70, critical: 90},
      memory: %{warning: 75, critical: 90}
    })
    max_failures = Keyword.get(config, :max_consecutive_failures, 3)
    adapter = Application.get_env(:netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock)

    # Initial jitter to prevent thundering herd
    initial_delay = Keyword.get(opts, :initial_delay, :rand.uniform(poll_interval))
    Process.send_after(self(), :collect, initial_delay)

    state = %{
      device: device,
      poll_interval: poll_interval,
      thresholds: thresholds,
      max_failures: max_failures,
      adapter: adapter,
      ping_failures: 0
    }

    Logger.info("[Worker] Started for #{device.id} (delay: #{initial_delay}ms)")
    {:ok, state}
  end

  @impl true
  def handle_info(:collect, state) do
    state = do_collect(state)
    Process.send_after(self(), :collect, state.poll_interval)
    {:noreply, state}
  end

  defp do_collect(%{device: device} = state) do
    case Ping.ping(device.ip_address) do
      :ok ->
        handle_ping_success(state)

      :timeout ->
        handle_ping_failure(state)

      {:error, reason} ->
        Logger.warning("[Worker] #{device.id} ping error: #{inspect(reason)}")
        handle_ping_failure(state)
    end
  end

  defp handle_ping_success(%{device: device, adapter: adapter, thresholds: thresholds} = state) do
    case adapter.collect(device) do
      {:ok, result} ->
        messages = build_messages(device.id, result, thresholds)

        Enum.each(messages, fn msg ->
          json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
          Publisher.publish(json)
        end)

      {:error, reason} ->
        Logger.warning("[Worker] #{device.id} SNMP failed: #{inspect(reason)}")
    end

    %{state | ping_failures: 0}
  end

  defp handle_ping_failure(%{device: device, max_failures: max} = state) do
    failures = state.ping_failures + 1

    if failures >= max do
      msg = build_device_down_message(device.id, failures)
      json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
      Publisher.publish(json)
    end

    %{state | ping_failures: failures}
  end
end
```

- [ ] **Step 4: 테스트 실행 — 통과 확인**

```bash
mix test test/netis_dash/collector/device_worker_test.exs --trace
```

Expected: 10 tests, 0 failures

- [ ] **Step 5: 커밋**

```bash
git add lib/netis_dash/collector/device_worker.ex test/netis_dash/collector/device_worker_test.exs
git commit -m "feat: add DeviceWorker with severity detection and message building"
```

---

## Task 6: WorkerSupervisor + Manager

**Files:**
- Create: `lib/netis_dash/collector/worker_supervisor.ex`
- Create: `lib/netis_dash/collector/manager.ex`
- Create: `test/netis_dash/collector/manager_test.exs`

- [ ] **Step 1: WorkerSupervisor 구현 (단순 DynamicSupervisor)**

```elixir
# lib/netis_dash/collector/worker_supervisor.ex
defmodule NetisDash.Collector.WorkerSupervisor do
  @moduledoc "DynamicSupervisor for DeviceWorker processes."
  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  def start_worker(device, opts \\ []) do
    spec = {NetisDash.Collector.DeviceWorker, {device, opts}}
    DynamicSupervisor.start_child(__MODULE__, spec)
  end

  def stop_worker(device_id) do
    case Registry.lookup(NetisDash.Collector.Registry, {:collector, device_id}) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(__MODULE__, pid)
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
end
```

- [ ] **Step 2: Manager 테스트 작성**

```elixir
# test/netis_dash/collector/manager_test.exs
defmodule NetisDash.Collector.ManagerTest do
  use NetisDash.DataCase

  alias NetisDash.Nms.Device
  alias NetisDash.Collector.Manager

  describe "device_diff/2" do
    test "identifies devices to start and stop" do
      current = MapSet.new(["SW-01", "SW-02", "SW-03"])
      db_ids = MapSet.new(["SW-02", "SW-03", "SW-04"])

      {to_start, to_stop} = Manager.device_diff(current, db_ids)

      assert to_start == MapSet.new(["SW-04"])
      assert to_stop == MapSet.new(["SW-01"])
    end

    test "no changes when sets are equal" do
      current = MapSet.new(["SW-01", "SW-02"])
      db_ids = MapSet.new(["SW-01", "SW-02"])

      {to_start, to_stop} = Manager.device_diff(current, db_ids)

      assert MapSet.size(to_start) == 0
      assert MapSet.size(to_stop) == 0
    end
  end
end
```

- [ ] **Step 3: 테스트 실행 — 실패 확인**

```bash
mix test test/netis_dash/collector/manager_test.exs --trace
```

Expected: FAIL

- [ ] **Step 4: Manager 구현**

```elixir
# lib/netis_dash/collector/manager.ex
defmodule NetisDash.Collector.Manager do
  @moduledoc "Manages device workers: syncs device list from DB, starts/stops workers."
  use GenServer
  require Logger

  alias NetisDash.Nms
  alias NetisDash.Collector.WorkerSupervisor

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  # Public API for testing
  def device_diff(current_ids, db_ids) do
    to_start = MapSet.difference(db_ids, current_ids)
    to_stop = MapSet.difference(current_ids, db_ids)
    {to_start, to_stop}
  end

  # Server callbacks

  @impl true
  def init(_opts) do
    config = Application.get_env(:netis_dash, NetisDash.Collector, [])
    sync_interval = Keyword.get(config, :sync_interval, 300_000)
    poll_interval = Keyword.get(config, :poll_interval, 60_000)

    state = %{
      device_ids: MapSet.new(),
      sync_interval: sync_interval,
      poll_interval: poll_interval
    }

    {:ok, state, {:continue, :initial_sync}}
  end

  @impl true
  def handle_continue(:initial_sync, state) do
    state = sync_devices(state)
    schedule_sync(state.sync_interval)
    {:noreply, state}
  end

  @impl true
  def handle_info(:sync, state) do
    state = sync_devices(state)
    schedule_sync(state.sync_interval)
    {:noreply, state}
  end

  defp sync_devices(state) do
    devices =
      try do
        Nms.list_collectible_devices()
      rescue
        e ->
          Logger.warning("[Manager] DB sync failed: #{inspect(e)}, keeping current workers")
          :error
      end

    if devices == :error, do: throw(:skip)

    db_ids = devices |> Enum.map(& &1.id) |> MapSet.new()
    {to_start, to_stop} = device_diff(state.device_ids, db_ids)

    # Stop removed devices
    Enum.each(to_stop, fn id ->
      Logger.info("[Manager] Stopping worker for #{id}")
      WorkerSupervisor.stop_worker(id)
    end)

    # Start new devices with jitter
    devices_to_start = Enum.filter(devices, &MapSet.member?(to_start, &1.id))

    Enum.each(devices_to_start, fn device ->
      jitter = :rand.uniform(state.poll_interval)
      Logger.info("[Manager] Starting worker for #{device.id} (jitter: #{jitter}ms)")
      WorkerSupervisor.start_worker(device, initial_delay: jitter)
    end)

    %{state | device_ids: db_ids}
  catch
    :skip -> state
  end

  defp schedule_sync(interval) do
    Process.send_after(self(), :sync, interval)
  end
end
```

- [ ] **Step 5: 테스트 실행 — 통과 확인**

```bash
mix test test/netis_dash/collector/manager_test.exs --trace
```

Expected: 2 tests, 0 failures

- [ ] **Step 6: 커밋**

```bash
git add lib/netis_dash/collector/worker_supervisor.ex lib/netis_dash/collector/manager.ex lib/netis_dash/collector/device_worker.ex test/netis_dash/collector/manager_test.exs
git commit -m "feat: add WorkerSupervisor and Manager for device lifecycle"
```

---

## Task 7: Collector.Supervisor + Application 통합

**Files:**
- Create: `lib/netis_dash/collector/supervisor.ex`
- Modify: `lib/netis_dash/application.ex`

- [ ] **Step 1: Supervisor 구현**

```elixir
# lib/netis_dash/collector/supervisor.ex
defmodule NetisDash.Collector.Supervisor do
  @moduledoc "Top-level supervisor for the Collector subsystem."
  use Supervisor

  def start_link(init_arg) do
    Supervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    children = [
      {Registry, keys: :unique, name: NetisDash.Collector.Registry},
      NetisDash.Collector.WorkerSupervisor,
      NetisDash.Collector.Publisher,
      NetisDash.Collector.Manager
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end
end
```

- [ ] **Step 2: application.ex 수정**

`lib/netis_dash/application.ex`에서 `pipeline_child` 블록 아래에 추가:

```elixir
collector_config = Application.get_env(:netis_dash, NetisDash.Collector, [])
collector_enabled = Keyword.get(collector_config, :enabled, true)

collector_child = if collector_enabled, do: [NetisDash.Collector.Supervisor], else: []
```

그리고 `children` 결합을 수정:

```elixir
children =
  base_children ++
  pipeline_child ++
  collector_child ++
  [
    NetisDashWeb.Endpoint
  ]
```

- [ ] **Step 3: 기존 테스트 통과 확인**

```bash
mix test --trace
```

Expected: 모든 기존 테스트 PASS (test.exs에서 Collector disabled이므로 영향 없음)

- [ ] **Step 4: 커밋**

```bash
git add lib/netis_dash/collector/supervisor.ex lib/netis_dash/application.ex
git commit -m "feat: integrate Collector.Supervisor into application supervision tree"
```

---

## Task 8: EventProcessor traffic_update 지원 추가

**Files:**
- Modify: `lib/netis_dash/events/event_processor.ex`
- Modify: `test/netis_dash/pipeline/message_handler_test.exs` (확인)

- [ ] **Step 1: EventProcessor에 traffic_update build_message 절 추가**

`lib/netis_dash/events/event_processor.ex`에서 `build_message("interface_change", ...)` 절 위에 추가:

```elixir
defp build_message("traffic_update", device_id, %{"traffic_in" => tin, "traffic_out" => tout}),
  do: "#{device_id} Traffic IN:#{format_bytes(tin)} OUT:#{format_bytes(tout)}"
```

그리고 헬퍼 함수 추가 (모듈 맨 아래, `parse_timestamp` 위):

```elixir
defp format_bytes(bytes) when is_integer(bytes) and bytes >= 1_000_000_000,
  do: "#{Float.round(bytes / 1_000_000_000, 1)}GB"
defp format_bytes(bytes) when is_integer(bytes) and bytes >= 1_000_000,
  do: "#{Float.round(bytes / 1_000_000, 1)}MB"
defp format_bytes(bytes) when is_integer(bytes),
  do: "#{bytes}B"
defp format_bytes(_), do: "N/A"
```

- [ ] **Step 2: 테스트 실행**

```bash
mix test --trace
```

Expected: 모든 테스트 PASS

- [ ] **Step 3: 커밋**

```bash
git add lib/netis_dash/events/event_processor.ex
git commit -m "feat: add traffic_update message format to EventProcessor"
```

---

## Task 9: E2E 통합 테스트

**Files:**
- Create: `test/netis_dash/collector/integration_test.exs`

- [ ] **Step 1: 통합 테스트 작성**

이 테스트는 Docker(RabbitMQ)가 실행 중일 때만 동작합니다. `@tag :integration`으로 기본 실행에서 제외합니다.

```elixir
# test/netis_dash/collector/integration_test.exs
defmodule NetisDash.Collector.IntegrationTest do
  use NetisDash.DataCase

  @moduletag :integration

  alias NetisDash.Nms.Device
  alias NetisDash.Collector.{Publisher, DeviceWorker}
  alias NetisDash.Collector.SNMP.Mock

  setup do
    # 테스트용 장비 생성
    {:ok, device} =
      %Device{}
      |> Device.changeset(%{
        id: "TEST-INT-01", name: "Integration Test Device",
        ip_address: "127.0.0.1", device_type: "switch",
        collect_enabled: true
      })
      |> Repo.insert()

    %{device: device}
  end

  test "Mock SNMP → build_messages → publish creates valid messages", %{device: device} do
    thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}

    {:ok, snmp_result} = Mock.collect(device)
    messages = DeviceWorker.build_messages(device.id, snmp_result, thresholds)

    assert length(messages) == 3
    types = Enum.map(messages, & &1.type) |> Enum.sort()
    assert types == ["cpu_update", "memory_update", "traffic_update"]

    # 각 메시지를 JSON으로 직렬화 가능한지 확인
    Enum.each(messages, fn msg ->
      json = Publisher.build_message(msg.device_id, msg.type, msg.severity, msg.data)
      assert {:ok, decoded} = Jason.decode(json)
      assert decoded["device_id"] == "TEST-INT-01"
    end)
  end

  test "published message is compatible with EventProcessor", %{device: device} do
    alias NetisDash.Events.EventProcessor

    thresholds = %{cpu: %{warning: 70, critical: 90}, memory: %{warning: 75, critical: 90}}
    {:ok, snmp_result} = Mock.collect(device)
    messages = DeviceWorker.build_messages(device.id, snmp_result, thresholds)

    cpu_msg = Enum.find(messages, &(&1.type == "cpu_update"))
    json = Publisher.build_message(cpu_msg.device_id, cpu_msg.type, cpu_msg.severity, cpu_msg.data)

    # EventProcessor가 이 메시지를 처리할 수 있는지 확인
    assert {:ok, event} = EventProcessor.process(json)
    assert event.device_id == "TEST-INT-01"
    assert event.type == "cpu_update"
    assert is_binary(event.message)
  end
end
```

- [ ] **Step 2: 통합 테스트 실행**

```bash
mix test test/netis_dash/collector/integration_test.exs --trace --include integration
```

Expected: 2 tests, 0 failures

- [ ] **Step 3: test_helper.exs에 integration 태그 제외 설정 확인**

`test/test_helper.exs`에 추가 (이미 없다면):

```elixir
ExUnit.configure(exclude: [:integration])
```

- [ ] **Step 4: 전체 테스트 실행**

```bash
mix test --trace
```

Expected: 모든 테스트 PASS (integration 테그는 제외됨)

- [ ] **Step 5: 커밋**

```bash
git add test/netis_dash/collector/integration_test.exs test/test_helper.exs
git commit -m "test: add Collector integration test with EventProcessor compatibility"
```

---

## Task 10: 수동 E2E 검증 + seeds 업데이트

**Files:**
- Modify: `priv/repo/seeds.exs`

- [ ] **Step 1: 서버 시작하여 Collector 동작 확인**

```bash
mix phx.server
```

로그에서 다음 메시지 확인:
- `[Publisher] Connected to RabbitMQ`
- `[Manager] Starting worker for SW-CORE-01 (jitter: ...ms)`
- `[Manager] Starting worker for SW-CORE-02 (jitter: ...ms)`
- ... (collect_enabled=true인 장비들)

60초 후 LiveView 대시보드에서 메트릭이 실시간 업데이트되는지 확인:
- http://localhost:4000 접속
- CPU/Memory 수치가 변경되는지 확인
- 이벤트 스트림에 새 이벤트가 나타나는지 확인

- [ ] **Step 2: 최종 커밋**

```bash
git add -A
git commit -m "feat: complete Collector Agent with SNMP Mock polling and RabbitMQ publishing"
```
