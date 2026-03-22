# NetisDash Collector Agent 설계 스펙

> **Date:** 2026-03-22
> **Status:** Approved
> **Scope:** SNMP 폴링 + ICMP ping 수집 에이전트를 netis_dash 프로젝트 내에 구현

---

## 1. 개요

기존 Java 수집 에이전트를 대체하여, netis_dash Elixir 프로젝트 내에 OTP 기반 수집 에이전트를 구현한다. 장비별 독립 GenServer 프로세스가 SNMP 폴링과 ICMP ping을 수행하고, 결과를 RabbitMQ에 발행하여 기존 Broadway 파이프라인과 연동한다.

### 1차 범위

- SNMP v1/v2c 폴링: CPU, Memory, Interface 트래픽
- ICMP ping: 장비 생존 확인
- 고정 주기 스케줄링 (기본 60초)
- Mock SNMP 어댑터로 개발, 나중에 실 장비 연결

### 범위 밖 (Phase 2)

- SNMP v3 인증
- SNMP Trap 수신
- SSH/Telnet 설정 백업
- ARP 테이블 수집
- 프로필 기반 가변 주기 스케줄링

---

## 2. 아키텍처

```
┌─────────────────────────────────────────────────────┐
│ NetisDash Application                                │
│                                                      │
│  ┌──────────────┐    ┌──────────────────────────┐   │
│  │ Collector     │    │ Pipeline (기존)           │   │
│  │ Supervisor    │    │                          │   │
│  │  ├ Worker:01  │───▶│ RabbitMQ ──▶ Broadway    │   │
│  │  ├ Worker:02  │    │            ──▶ PubSub    │   │
│  │  └ Worker:N   │    │            ──▶ Redis     │   │
│  └──────┬───────┘    │            ──▶ DB        │   │
│         │            └──────────────────────────┘   │
│         │                          │                 │
│  ┌──────▼───────┐    ┌────────────▼─────────────┐   │
│  │ SNMP/ICMP    │    │ LiveView (기존)           │   │
│  │ 시뮬레이터    │    │ Dashboard, EventStream   │   │
│  └──────────────┘    └──────────────────────────┘   │
└─────────────────────────────────────────────────────┘
```

**흐름:**
1. `Collector.Manager`가 DB에서 장비 목록 조회 → 장비별 `DeviceWorker` 프로세스 생성
2. 각 `DeviceWorker`가 60초마다 SNMP 폴링 + ICMP ping 수행
3. 수집 결과를 JSON으로 RabbitMQ `dash.events` 큐에 발행 (메트릭별 개별 메시지)
4. 기존 Broadway 파이프라인이 소비 → Redis 캐시 갱신 → DB 저장 → PubSub → LiveView

---

## 3. Supervision Tree

```
Application
├── NetisDash.Repo                    (기존)
├── NetisDash.Cache.Redis             (기존)
├── Phoenix.PubSub                    (기존)
├── NetisDash.Pipeline.EventPipeline  (기존 Broadway)
├── NetisDash.Collector.Supervisor    (신규 - Supervisor, :rest_for_one)
│   ├── {Registry, name: Collector.Registry}
│   ├── Collector.WorkerSupervisor    (DynamicSupervisor)
│   ├── Collector.Publisher           (GenServer - AMQP 발행)
│   └── Collector.Manager             (GenServer - 장비 동기화)
│       ├── starts DeviceWorker "SW-CORE-01" via WorkerSupervisor
│       ├── starts DeviceWorker "SW-CORE-02" via WorkerSupervisor
│       └── ...
└── NetisDashWeb.Endpoint             (기존)
```

**`:rest_for_one` 전략 이유:**
- Registry, WorkerSupervisor, Publisher가 먼저 시작되어야 Manager가 Worker를 생성할 수 있음
- Manager가 크래시해도 기존 Worker들은 보존됨

### application.ex 통합

기존 EventPipeline과 동일한 패턴으로 `enabled` 토글:

```elixir
# application.ex
collector_child =
  if Application.get_env(:netis_dash, NetisDash.Collector)[:enabled] do
    [NetisDash.Collector.Supervisor]
  else
    []
  end

children = base_children ++ pipeline_child ++ collector_child ++ [NetisDashWeb.Endpoint]
```

---

## 4. 모듈 상세

### 4.1 Collector.Supervisor (Supervisor)

- `:rest_for_one` 전략
- 자식: Registry → WorkerSupervisor → Publisher → Manager (순서 중요)

### 4.2 Collector.Manager (GenServer)

- **시작 시:** `Nms.list_collectible_devices/0` 호출 → WorkerSupervisor를 통해 Worker 생성
- **5분마다:** DB 재조회하여 장비 목록 동기화 (추가된 장비 → Worker 시작, 삭제된 장비 → Worker 종료)
- 장비 목록을 내부 state로 관리 (MapSet of device_id)
- 초기 Worker 생성 시 랜덤 지터(0~poll_interval) 적용하여 thundering herd 방지

### 4.3 Collector.WorkerSupervisor (DynamicSupervisor)

- DeviceWorker 프로세스들의 감독
- `:transient` 재시작 전략 (정상 종료 시 재시작 안 함, 크래시 시 재시작)

### 4.4 Collector.DeviceWorker (GenServer)

- 장비 1대 담당. `Collector.Registry`에 `{:collector, device_id}`로 등록
- `Process.send_after/3`로 60초 타이머 반복
- 수집 사이클:
  1. ICMP ping → 실패 시 ping 연속 실패 카운트 증가, SNMP 건너뜀
  2. ping 성공 시 SNMP 폴링 (CPU, Memory, Interface)
  3. severity 판정
  4. **메트릭별 개별 메시지** 발행 (cpu_update, memory_update, traffic_update 각각)
- State: `%{device: %Device{}, ping_failures: 0, adapter: module()}`
- ping 연속 실패만 `device_down` 이벤트 트리거. SNMP 타임아웃은 해당 메트릭 발행을 건너뜀 (장비는 reachable하므로 down이 아님)

### 4.5 Collector.Publisher (GenServer)

- AMQP 연결 + 채널 관리 (`amqp` 라이브러리, 이미 broadway_rabbitmq의 전이 의존성으로 설치됨 v4.1.0)
- `publish(message)` API: JSON 직렬화 → `dash.events` 큐에 발행
- 연결 끊김 시 자동 재연결 시도
- fire-and-forget: 발행 실패 시 메시지 버림 (수집은 계속)

### 4.6 Collector.SNMP.Agent (Behaviour)

```elixir
@callback collect(device :: Device.t()) ::
  {:ok, %{cpu_usage: float(), memory_usage: float(), interfaces: list()}} |
  {:error, term()}
```

### 4.7 Collector.SNMP.Mock

- 시뮬레이터 구현체. 장비별로 기준값 주위로 랜덤 변동하는 메트릭 생성
- CPU: 30~95% 범위, Memory: 40~90% 범위
- 가끔 비정상 값 생성하여 warning/critical 이벤트 테스트 가능

### 4.8 Collector.Ping

- 시스템 `ping` 명령 래핑 (`System.cmd/3`)
- Windows: `ping -n 1 -w 3000 {ip}`
- Linux: `ping -c 1 -W 3 {ip}`
- **IP 주소 유효성 검증:** 발신 전 `:inet.parse_address/1`로 IP 포맷 검증하여 커맨드 인젝션 방지
- 반환: `:ok | :timeout`

---

## 5. DB 스키마 변경

### devices 테이블 컬럼 추가 (Ecto migration)

```sql
ALTER TABLE devices ADD COLUMN snmp_version VARCHAR(4) DEFAULT '2c';
ALTER TABLE devices ADD COLUMN snmp_community VARCHAR(100) DEFAULT 'public';
ALTER TABLE devices ADD COLUMN snmp_port INTEGER DEFAULT 161;
ALTER TABLE devices ADD COLUMN collect_enabled BOOLEAN DEFAULT true;
```

### Device Ecto 스키마 업데이트

`lib/netis_dash/nms/device.ex`에 새 필드 추가:

```elixir
field :snmp_version, :string, default: "2c"
field :snmp_community, :string, default: "public"
field :snmp_port, :integer, default: 161
field :collect_enabled, :boolean, default: true
```

`changeset/2`에도 새 필드를 `cast/3` 목록에 추가.

### Nms 컨텍스트 함수 추가

`lib/netis_dash/nms/nms.ex`에 수집 대상 조회 함수 추가:

```elixir
def list_collectible_devices do
  Device
  |> where([d], d.collect_enabled == true)
  |> Repo.all()
end
```

---

## 6. 데이터 흐름

### DeviceWorker 수집 사이클

```
Timer tick (60초)
  │
  ├─ 1) ICMP Ping
  │     ├─ 성공 → ping_failures = 0
  │     └─ 실패 → ping_failures += 1
  │           └─ 3회 연속 실패 시: 발행 {"type":"device_down", ...}
  │
  └─ 2) SNMP Poll (ping 성공 시만)
        ├─ CPU OID → cpu_usage
        ├─ Memory OID → memory_usage
        └─ Interface OID → traffic_in/out
              │
              └─ 메트릭별 개별 메시지 발행 (3건)
```

### 발행 메시지 포맷

기존 EventProcessor/MessageHandler가 처리하는 포맷과 동일. **메트릭별 개별 메시지**로 발행:

**cpu_update:**
```json
{
  "type": "cpu_update",
  "device_id": "SW-CORE-01",
  "severity": "warning",
  "timestamp": "2026-03-22T10:00:00.000000Z",
  "data": {"cpu_usage": 85}
}
```

**memory_update:**
```json
{
  "type": "memory_update",
  "device_id": "SW-CORE-01",
  "severity": "normal",
  "timestamp": "2026-03-22T10:00:00.000000Z",
  "data": {"memory_usage": 62}
}
```

**traffic_update:**
```json
{
  "type": "traffic_update",
  "device_id": "SW-CORE-01",
  "severity": "normal",
  "timestamp": "2026-03-22T10:00:00.000000Z",
  "data": {"traffic_in": 1048576, "traffic_out": 524288}
}
```

**device_down (ping 3회 연속 실패 시):**
```json
{
  "type": "device_down",
  "device_id": "SW-CORE-01",
  "severity": "critical",
  "timestamp": "2026-03-22T10:00:00.000000Z",
  "data": {"reason": "ping_timeout", "consecutive_failures": 3}
}
```

이 포맷은 기존 `MessageHandler.build_pubsub_topic/1`의 라우팅과 정확히 매칭:
- `cpu_update` → `"nms:top:cpu"`
- `memory_update` → `"nms:top:memory"`
- `traffic_update` → `"nms:top:traffic"`
- `device_down` → `"event:stream"`

### Severity 판정 기준

| 메트릭 | normal | warning | critical |
|--------|--------|---------|----------|
| CPU | < 70% | 70~90% | > 90% |
| Memory | < 75% | 75~90% | > 90% |
| Ping | 응답 | - | 무응답(3회 연속) → down |

---

## 7. 설정

```elixir
# config/config.exs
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

# config/dev.exs
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock

# config/prod.exs
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Real

# config/test.exs
config :netis_dash, :snmp_adapter, NetisDash.Collector.SNMP.Mock
config :netis_dash, NetisDash.Collector, enabled: false
```

---

## 8. 에러 처리

| 상황 | 처리 |
|------|------|
| Ping 연속 3회 실패 | `device_down` 이벤트 발행. SNMP 건너뜀. 폴링은 계속 시도 |
| SNMP 타임아웃 | 해당 메트릭 발행 건너뜀 (장비가 ping 응답 중이므로 down은 아님). 로그만 기록 |
| Worker 프로세스 크래시 | DynamicSupervisor가 자동 재시작 (`:transient`) |
| RabbitMQ 연결 끊김 | Publisher가 자동 재연결 시도. 연결 복구 전 메시지는 버림 |
| DB 연결 끊김 | Manager의 장비 목록 동기화 실패 → 기존 Worker 유지, 다음 동기화 때 재시도 |

---

## 9. 의존성 추가

`amqp` 라이브러리가 이미 `broadway_rabbitmq`의 전이 의존성으로 설치되어 있음 (v4.1.0). 별도 추가 불필요. Publisher에서 직접 `AMQP.Connection`, `AMQP.Channel`, `AMQP.Basic` 모듈을 사용.

SNMP 라이브러리는 Phase 2에서 Real 어댑터 구현 시 추가. 1차에서는 Mock만 사용.

---

## 10. 테스트 전략

| 레이어 | 테스트 내용 | 방식 |
|--------|------------|------|
| `SNMP.Mock` | 랜덤 메트릭이 올바른 포맷 반환 | 단위 테스트 |
| `Ping` | ping 결과 파싱 (성공/실패), IP 검증 | 단위 테스트 |
| `DeviceWorker` | 수집 사이클, severity 판정, ping 실패 카운트, 메트릭별 개별 발행 | Mock 어댑터로 단위 테스트 |
| `Publisher` | JSON 직렬화, 큐 발행 | Mock AMQP로 단위 테스트 |
| `Manager` | 장비 목록 동기화, Worker 생성/제거, 초기 지터 | 단위 테스트 |
| E2E | Worker → RabbitMQ → Broadway → Redis/DB → PubSub | Docker 통합 테스트 |

---

## 11. 파일 구조

```
lib/netis_dash/collector/
├── supervisor.ex           # Supervisor (:rest_for_one)
├── manager.ex              # 장비 목록 관리, Worker 생성/제거
├── worker_supervisor.ex    # DynamicSupervisor
├── device_worker.ex        # 장비별 수집 GenServer
├── publisher.ex            # RabbitMQ 발행
├── ping.ex                 # ICMP ping (IP 검증 포함)
└── snmp/
    ├── agent.ex            # Behaviour 정의
    └── mock.ex             # 시뮬레이터 구현

lib/netis_dash/nms/
├── device.ex               # (수정) snmp_version, snmp_community, snmp_port, collect_enabled 필드 추가
└── nms.ex                  # (수정) list_collectible_devices/0 함수 추가

priv/repo/migrations/
└── YYYYMMDDHHMMSS_add_snmp_fields_to_devices.exs
```
