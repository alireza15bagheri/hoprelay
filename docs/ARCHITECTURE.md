# HopRelay — Architecture

**Status:** Planning baseline. Describes the target architecture to be implemented by [`docs/EXECUTION_PLAN.md`](EXECUTION_PLAN.md); no implementation code exists yet.
**Sources:** handoff `HopRelay.md` v1.0 (§6–§15) plus gap-resolution ADRs in [`DECISIONS.md`](DECISIONS.md).

---

## 1. Architectural principles

1. **Stateless application tier (hard requirement, handoff C1):** API, Celery workers, and Celery Beat hold no authoritative state. No PVCs, no local files as source of truth, no in-memory sessions, no in-process schedulers/threads/`asyncio.create_task` background work, no local caches, no SQLite. All pods can be killed and rescheduled at any time.
2. **Single image, three commands (C5):** one Docker image runs the FastAPI API (`uvicorn`), Celery worker, and Celery Beat, differing only by `command`.
3. **Externalized state:** PostgreSQL = system of record; Redis = cache, rate limits, refresh-token/revocation store, Celery broker/results; MinIO = export objects; Elasticsearch = log sink only (app code never calls it).
4. **Redirect hot path is read-mostly and non-blocking:** Redis cache-aside → Postgres only on cache miss; click recording is enqueued to Celery, never written to Postgres synchronously; analytics enqueue failures never fail the redirect.
5. **Idempotency and at-least-once delivery:** click events keyed by API-generated `click_id` (`ON CONFLICT DO NOTHING`), export objects at deterministic keys, rollups recomputed idempotently under an advisory lock.
6. **Operable by default:** `/healthz` (liveness, process only), `/readyz` (readiness, Postgres + Redis ping), `/startupz` (migration readiness); JSON logs on stdout; graceful shutdown with `preStop` drain; migrations as a Kubernetes Job, never at pod startup.
7. **Least privilege & no secrets in artifacts:** non-root containers, read-only root filesystem with `/tmp` `emptyDir`, NetworkPolicies restricting ingress/egress, placeholders only in committed Secret templates, redaction in logs.

---

## 2. Layer diagram

```mermaid
flowchart TB
  subgraph Client["Client / Untrusted Network"]
    U[Browser / API client / k6 load generator]
  end

  subgraph Edge["Edge / Ingress"]
    ING["Ingress (ingress-nginx on kind)\nhoprelay.local (API) · kibana.local (dev, optional)"]
  end

  subgraph App["Application tier — namespace hoprelay (stateless pods)"]
    API["API Deployment ×2..10 (HPA CPU)\nFastAPI + uvicorn workers\n/healthz /readyz /startupz"]
    WRK["Worker Deployment ×1..N\nCelery worker --concurrency=4"]
    BEAT["Beat Deployment ×1 (Recreate)\nCelery Beat every 300s"]
    MIG["migrate Job\nalembic upgrade head"]
  end

  subgraph State["Stateful backing services (outside app pods)"]
    PG[("PostgreSQL 16\nsystem of record")]
    RD[("Redis 7\nDB0 cache/state · DB1 broker\nDB2 results · DB3 rate/revocation")]
    MINIO[("MinIO\nbucket: reports (private)")]
    ES[("Elasticsearch 8\nhoprelay-logs-* indices")]
    KIB["Kibana 8 (dev)"]
  end

  subgraph Obs["Observability pipeline"]
    FB["Fluent Bit DaemonSet\n/var/log/containers tail + kubernetes filter"]
  end

  U --> ING --> API
  U -. "presigned GET (local port-forward/endpoint)" .-> MINIO
  API --> RD
  API --> PG
  API -- "apply_async record_click" --> RD
  API -- "presigned URL / object ops" --> MINIO
  WRK --> RD
  WRK --> PG
  WRK --> MINIO
  BEAT --> RD
  MIG --> PG
  API -. "stdout JSON only" .-> FB
  WRK -. "stdout JSON only" .-> FB
  BEAT -. "stdout JSON only" .-> FB
  FB --> ES --> KIB
```

Layer responsibilities:

| Layer | Owns | Never does |
|---|---|---|
| Ingress | TLS termination (production), host routing, client IP forwarding headers | business logic |
| API pods | Auth, link metadata, redirect hot path, stats read/cache, export enqueue/status, health probes | synchronous click writes, background threads, local state, direct ES calls |
| Worker pods | `record_click`, `rollup_daily_clicks`, `export_report` tasks; MinIO writes; DB updates | serve HTTP, hold task state across pods |
| Beat pod (singleton) | Schedule `rollup_daily_clicks` every 300 s | make rollups safe alone (advisory lock is defense-in-depth) |
| migrate Job | `alembic upgrade head` before API rollout | run on pod startup |
| PostgreSQL | users, short_urls, click_events, rollups, rollup_state, alembic_version | — |
| Redis | cache (`link:*`, `stats:*`), rate limits, refresh tokens, revocations, Celery broker/results, export metadata | act as durable system of record for links/clicks |
| MinIO | `reports` bucket CSV objects (`exports/{code}/{task_id}.csv`) | store source-of-truth metadata |
| Elasticsearch/Kibana | log storage/query/visualization (dev-only local stack) | feed the application; app must never depend on it |
| Fluent Bit DaemonSet | tail container logs, attach Kubernetes metadata, ship to ES | parse business logic or mutate app behavior |

---

## 3. Stateful data boundaries

| Store | Authoritative for | Ephemeral / rebuildable | Loss impact |
|---|---|---|---|
| PostgreSQL 16 | `users`, `short_urls`, `click_events` (append-only), `click_daily_rollup` + dimension rollups, `rollup_state`, Alembic version | Derived rollups are recomputable only while `click_events` exist | System of record loss = product data loss; requires backup/restore (RUNBOOK) |
| Redis 7 | Refresh-token store (`refresh:{user_id}:{token_id}`), access-token revocations (`revoked:{jti}`), throttle/rate keys | `link:{code}`, `stats:{code}`, Celery broker/results, export metadata | Queued clicks lost (handoff R1 accepted bounded loss); cache/miss fallback to Postgres; active sessions invalidated (re-login) |
| MinIO `reports` | Generated CSV export objects (deterministic keys, overwrite-safe) | Exports can be regenerated from Postgres rollups | Download failures until re-export |
| Elasticsearch | Log documents (`hoprelay-logs-YYYY.MM.DD`, ILM hot 7d/warm 30d/delete 90d) | Rebuildable only from retained container logs; ILM deletes after 90d | Observability gap; serving unaffected |
| App pods (API/worker/Beat) | **Nothing authoritative** | Everything (config via env) | Zero data loss; rescheduled pods resume from external stores |

**Redis logical DBs (ADR-0008):** DB 0 (`REDIS_URL`) = cache and metadata keys `link:*`, `stats:*`, `refresh:*`, `export:{task_id}`; DB 1 (`CELERY_BROKER_URL`) = Celery broker; DB 2 (`CELERY_RESULT_BACKEND`) = Celery results (`celery-task-meta-*`, TTL 24 h); DB 3 (derived from `REDIS_URL` by switching the DB index to `/3`, optional override `REDIS_STATE_URL`) = `ratelimit:*` and `revoked:*`. Key names, patterns, and TTLs are exactly handoff §8.2 plus `export:{task_id}` (TTL 24 h, ADR-0010).

**PostgreSQL schema (handoff §8.1) plus gap-resolution extensions (ADR-0010):**

```sql
-- Handoff schema: users, short_urls, click_events, click_daily_rollup, rollup_state
-- Required extension: CREATE EXTENSION IF NOT EXISTS citext; (for users.email CITEXT)
-- gen_random_uuid() is built into supported PostgreSQL 16.

-- Additive extension (ADR-0010) so /stats never scans click_events at request time:
CREATE TABLE click_referrer_daily_rollup (
  short_url_id UUID NOT NULL REFERENCES short_urls(id) ON DELETE CASCADE,
  day          DATE NOT NULL,
  referrer     TEXT NOT NULL,          -- normalized; empty string = direct/unknown
  click_count  BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (short_url_id, day, referrer)
);

CREATE TABLE click_country_daily_rollup (
  short_url_id UUID NOT NULL REFERENCES short_urls(id) ON DELETE CASCADE,
  day          DATE NOT NULL,
  country      TEXT NOT NULL,          -- 'unknown' when GeoIP skipped (ADR-0009)
  click_count  BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (short_url_id, day, country)
);
```

No other changes to handoff tables/columns/indexes/constraints are permitted without an ADR.

---

## 4. Trust boundaries

1. **Internet/client → Ingress (untrusted → DMZ):** all external input is untrusted. URL validation accepts only `http`/`https`; request IDs are validated and regenerated if malformed; rate limiting protects create/redirect; ingress is the only allowed ingress path to API pods via NetworkPolicy. Production terminates TLS at ingress; local kind uses HTTP on `hoprelay.local`.
2. **Ingress → API namespace (DMZ → app zone):** NetworkPolicy admits API ingress only from the ingress controller namespace and allows API egress only to DNS, PostgreSQL, Redis, MinIO. Client IP for rate limiting/`ip_hash` is derived from trusted proxy headers set by ingress; uvicorn proxy-header trust is restricted to the ingress network, never arbitrary clients (prevents spoofed `X-Forwarded-For`; verified in `5.7`/`7.4`).
3. **App zone → stateful services (segmented):**
   - API: egress DNS + PostgreSQL:5432 + Redis:6379 + MinIO:9000.
   - Worker: egress DNS + PostgreSQL + Redis + MinIO.
   - Beat: egress DNS + Redis only.
   - Stateful backing services: ingress only from their sanctioned clients (Postgres from API/worker/migrate; Redis from API/worker/Beat; MinIO from API/worker + local operator port-forward; ES from Fluent Bit/Kibana/local operator; Kibana local port-forward/dev ingress).
   - Default-deny egress/ingress where feasible; unexpected egress test in `7.4`.
4. **Secrets boundary:** Secrets exist only in Kubernetes `Secret` objects (dev generated, never committed) or local untracked `.env`; mounted as env vars into the minimum workloads that need them. No secrets in images, logs, evidence files, or committed manifests (templates use placeholders). Rotation and compromise procedures are in `docs/RUNBOOK.md` (placeholders until Phase 7).
5. **Observability boundary:** App pods emit JSON to stdout only; no app → Elasticsearch network path (C4). Fluent Bit has read-only host log mounts + minimal RBAC (`get/list/watch` pods/namespaces). Elasticsearch/Kibana in v1 are **dev-only** with security disabled and must be reachable only on loopback/port-forward or a local-only hostname; never exposed publicly. Production uses managed Elastic Cloud/ECK with auth (stretch `ST.6`).
6. **Presigned URL boundary:** MinIO presigned GET URLs are bearer capabilities limited to one object key and 1-hour TTL. They are generated with a client-reachable public endpoint (`MINIO_PUBLIC_ENDPOINT`, ADR-0016), never logged (redact query strings), and the bucket stays private. In local kind, downloads use a documented port-forward/endpoint mapping.

---

## 5. Request flows (target behavior)

**Flow A — Create short link:** Client → Ingress → API → optional Bearer JWT validation → rate-limit check (`RATE_LIMIT_CREATE_AUTH=60/min`, `RATE_LIMIT_CREATE_ANON=10/min` per IP) → validate `original_url` scheme (`http`/`https`) → generate 7-char base62 code (collision retry ≤ 5 against Postgres unique constraint) → insert `short_urls` → populate Redis `link:{code}` TTL 1 h → `201 {code, short_url, original_url, expires_at, created_at}`.

**Flow B — Redirect hot path (`GET /{code}`):** Client → Ingress → API → validate/reserved-route exclusion → rate limit (configurable redirect limit, fail-open per ADR-0011) → Redis `GET link:{code}` → hit: deserialize; miss: `SELECT` from Postgres, populate Redis (`SET ... EX 3600`), continue → missing → 404; inactive/expired → 410 → generate `click_id` (UUID4), `clicked_at` (UTC now), `ip_hash = sha256(client_ip + IP_HASH_SALT)`, user agent, referrer, `request_id` → `record_click.apply_async(...)` (non-blocking relative to response; exceptions caught and logged with `request_id` + `short_code`; redirect still returns) → `302 Location: original_url`.
**Critical invariant:** no synchronous Postgres `INSERT`/`UPDATE` and no threads/`asyncio.create_task` in this path.

**Flow C — Click ingestion (`record_click`):** Worker consumes JSON task → resolves `short_url_id` by `short_code` (missing code → structured warning, ack without insert) → `INSERT INTO click_events (...) VALUES (...) ON CONFLICT (click_id) DO NOTHING` → `autoretry_for=(OperationalError,)`, `max_retries=3`, `retry_backoff=True` → ack → structured log carrying `request_id`, `task_id`, `short_code`. `country` is NULL (GeoIP skipped v1). `ip_hash` is computed in the API so raw IPs are never enqueued or logged.

**Flow D — Rollup (`rollup_daily_clicks`, Beat every 300 s):** Worker acquires `pg_try_advisory_lock(<constant hash>)` (if not acquired: log skip and return) → select unrolled `click_events` with `rolled_up_at IS NULL` and `clicked_at >= now() - interval '24 hours'` → determine affected `(short_url_id, UTC day)` pairs → for each pair recompute exact counts and `COUNT(DISTINCT ip_hash)` for that day from `click_events` (so unique visitors stay exact across batches) → upsert `click_daily_rollup` and dimension rollup tables (referrers/countries) → update `short_urls.click_count_cached = SUM(click_daily_rollup.click_count)` → mark processed events `rolled_up_at = now()` → update `rollup_state.last_run_at` → release lock in `finally`. Idempotent: rerunning without new events produces identical results; late events for a day trigger recomputation of the whole day.

**Flow E — Export:** `POST /api/v1/links/{code}/export` (optional auth) → validate link exists → enqueue `export_report(short_code, task_id, request_id)` → record `export:{task_id}` metadata in Redis (TTL 24 h) → `202 {task_id}`. Worker queries rollups + top lists, builds CSV (header + one row per rollup day), uploads to `reports/exports/{code}/{task_id}.csv` via internal endpoint, generates presigned GET URL (1 h) with public endpoint, stores `{status: "success", download_url}` in Celery result backend (never logs URL) → `GET /api/v1/exports/{task_id}` maps Celery state (`PENDING`/`STARTED` → pending/started, `SUCCESS` → success + URL, `FAILURE` → failure; unknown/expired → 404).

---

## 6. API contract & env contract deltas

The API surface is exactly handoff §10 (Auth, Links, Redirect, Export, Health, Error envelope). Implementation details fixed by ADRs:

- `GET /{code}` route registered **after** all fixed routes (`/docs`, `/openapi.json`, `/healthz`, `/readyz`, `/startupz`, `/api/v1/...`) and restricted to single-segment base62 codes; reserved names never collide with generated codes.
- `X-Request-ID`: accepted inbound only if it matches `^[A-Za-z0-9._-]{8,64}$`; otherwise regenerated (UUID); always returned in response header and attached to logs (`request_id`).
- Ownership (ADR-0013): `GET /links` lists only the authenticated owner's links; `PATCH /links/{code}` requires the owner (403 for non-owner, 404 unknown); metadata/stats/redirect remain readable per contract; anonymous links have `owner_id = NULL` and cannot be patched/deactivated in v1 (document in README known behavior).
- Local pagination defaults for `GET /links`: `limit` default 20 (max 100), `offset` default 0.

**Environment variables:** all handoff §13 variables keep their names and semantics. Planning adds three implementation-necessary variables (recorded in ADR-0011/0015/0016, documented by name only in `.env.example`) plus one optional derived override (`REDIS_STATE_URL`, ADR-0008; derived by switching `REDIS_URL` DB index to `/3` when unset):

| Variable | Example (local dev only) | Source | Purpose |
|---|---|---|---|
| `IP_HASH_SALT` | `<generated-local-secret>` | Secret | Salt for `sha256(ip + salt)`; raw IPs never stored/logged |
| `MINIO_PUBLIC_ENDPOINT` | `http://localhost:9000` | ConfigMap | Endpoint used only for presigning client-facing download URLs (internal `MINIO_ENDPOINT` remains for object operations) |
| `RATE_LIMIT_REDIRECT_PER_IP` | `6000/min` | ConfigMap | Configurable redirect rate limit (handoff specifies create limits only; ADR-0011) |

Test-only env names (documented in `.env.example`, never production): `TEST_DATABASE_URL`, `TEST_REDIS_URL`. Export task metadata also uses Redis key `export:{task_id}` (TTL 24 h) in addition to handoff §8.2 keys.

---

## 7. Graceful lifecycle & Kubernetes topology

| Workload | Kind / replicas | Key settings |
|---|---|---|
| `api` | Deployment, 2 (HPA 2–10 @ 70% CPU) | readiness `/readyz` (period 5, timeout 2), liveness `/healthz` (period 10, failureThreshold 3), startup `/startupz` (failureThreshold 30, period 2); `preStop` sleep 5; `terminationGracePeriodSeconds: 30`; non-root UID 10001; `readOnlyRootFilesystem: true`; `/tmp` `emptyDir`; `maxUnavailable: 0`, `maxSurge: 1`; PDB `minAvailable: 1`; topology spread `maxSkew: 1` (ScheduleAnyway on single-node kind); NetworkPolicy |
| `worker` | Deployment, 1 (HPA CPU fallback 1–4; KEDA stretch ST.1) | same image, `command: celery -A app.celery_app worker --loglevel=INFO --concurrency=4`; `task_acks_late`, `worker_prefetch_multiplier=1`, `task_reject_on_worker_lost=True`; NetworkPolicy |
| `beat` | Deployment, **1**, `strategy: Recreate` | `command: celery -A app.celery_app beat --loglevel=INFO`; advisory lock in rollup is defense-in-depth |
| `migrate` | Job (run before API rollout) | `alembic upgrade head`; script deletes/recreates Job for immutable spec on each deploy |
| backing | StatefulSets/Deployments (dev/test only) | Postgres, Redis (`appendonly yes`), MinIO + init Job, Elasticsearch (`-Xms512m -Xmx512m`, single-node), Kibana |
| `fluent-bit` | DaemonSet | tolerations for all taints, mounts `/var/log/containers` (+ pod log dirs), `kubernetes` filter, `es` output |
| `ingress-nginx` | Deployment (kind) | pinned version, host ports 80/443; `metrics-server` installed for HPA |

Celery config (handoff §11): broker DB 1, results DB 2, JSON only, UTC, `task_acks_late=True`, `worker_prefetch_multiplier=1`, `task_reject_on_worker_lost=True`, `visibility_timeout=3600` (documented risk R2: tasks > 1 h may be redelivered; tasks are designed < 5 s and idempotent), Beat `rollup_daily_clicks` every 300 s.

Shutdown sequence: Kubernetes marks pod terminating → endpoint removed + `preStop` sleep 5 s (propagation lag, handoff R7) → SIGTERM → uvicorn stops accepting, drains in-flight requests within remaining grace period; Celery worker finishes active task (acks late) within grace period; Beat exits cleanly. Grace = 30 s > preStop 5 s + drain budget.

---

## 8. Observability contract

- One JSON object per line to stdout. Mandatory fields: `timestamp` (UTC ISO-8601), `level`, `service` (`api` | `worker` | `beat`), `logger`, `message`, `request_id`; plus `task_id` in workers, `short_code` when relevant, `exc_info` on errors.
- FastAPI middleware reads/validates/regenerates `X-Request-ID`, stores in `contextvars`, echoes response header, adds request/access logs (never log bodies/auth headers/tokens/passwords/raw IPs).
- Celery base `Task` injects `request_id` from task headers into `contextvars`; worker hooks configure JSON logging in child processes (`worker_process_init`/`setup_logging`); `task_id` included on task logs.
- Redaction: passwords, JWTs/refresh tokens, `Authorization` headers, raw IPs, presigned URL query strings (`X-Amz-*`) never emitted; tokens are stored hashed/opaque as designed; `ip_hash` only.
- Fluent Bit tails container logs, enriches with Kubernetes metadata (`kubernetes.pod_name`, `kubernetes.namespace_name`, `kubernetes.labels.app`), ships to ES index `hoprelay-logs-YYYY.MM.DD` with ILM (hot 7d → warm 30d → delete 90d) and field mappings enabling `request_id`, error-rate, redirect-latency, and worker-failure searches in Kibana.
- ES outage must never affect API/worker behavior (stdout-only; verified in `6.5`/`7.2`).

---

## 9. Gap resolutions and explicit deviations from handoff

| Item | Handoff gap/ambiguity | Resolution (ADR) |
|---|---|---|
| Top referrers/countries served without scanning `click_events` | Schema has no dimension rollups | Additive `click_referrer_daily_rollup` / `click_country_daily_rollup` (ADR-0010) |
| Exact unique visitors across incremental rollups | Delta-summing uniques is incorrect | Recompute affected `(link, day)` from events; top-level `unique_visitors` = sum of daily uniques ("visitor-days"), documented (ADR-0010) |
| Redirect rate limit threshold | S9 says redirect is rate-limited; §13 has no value | Configurable `RATE_LIMIT_REDIRECT_PER_IP` default 6000/min; explicit load-test override documented (ADR-0011) |
| Redis behavior when unreachable | Redirect must fall back to PG; enqueue must log only | Cache miss fallback, rate-limit fail-open, enqueue exception swallow + log; all preserve 302 (ADR-0011) |
| Presigned MinIO URL reachability | Internal `minio:9000` not resolvable by client | `MINIO_PUBLIC_ENDPOINT` for signing only; local port mapping/port-forward (ADR-0016) |
| Export status for unknown task | Celery returns PENDING for unknown IDs | `export:{task_id}` metadata key TTL 24 h → 404 when unknown/expired (ADR-0010) |
| IP hash salt | FR-2 uses `sha256(ip + salt)`; no env var listed | `IP_HASH_SALT` Secret env (ADR-0015) |
| M5 vs M6 ordering | Logging pipeline depends on cluster + manifests | Phase 5 = Kubernetes platform, Phase 6 = observability, chaos/load in Phase 7 (ADR-0004) |
| ES deployment mechanism | "ECK recommended" but adds operator complexity/offline deps | Plain StatefulSet/Deployment in v1; ECK/managed is stretch ST.6 (ADR-0007) |
| Host capacity | Not stated in handoff; observed host 7.8 GiB RAM, 12 logical CPUs, 60 GB free | Trimmed profile: ≥7.5 GiB RAM, ≥4 CPUs, ≥40 GB free; WSL2 memory config; never compose + kind simultaneously (ADR-0003) |
