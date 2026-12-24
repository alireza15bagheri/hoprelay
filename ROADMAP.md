# HopRelay — Roadmap

**Status:** Planning baseline (v1). Implementation has not started.
**Companion documents:** [`README.md`](README.md) · [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md) · [`docs/DECISIONS.md`](docs/DECISIONS.md) · [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)

This roadmap gives the phase-level view: scope, dependency order, exit criteria, explicit non-goals, and stretch goals. The executable work queue lives in [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md) with step IDs (`1.1`, `1.2`, …). A phase is **not done** until its gate step records evidence in `docs/evidence/`.

---

## 1. Phase map and dependency order

| Phase | Name | Handoff milestone(s) | Depends on | Gate step |
|---|---|---|---|---|
| **1** | Foundation & Local Development Stack | M0 | — | `1.9` |
| **2** | Core API, Auth, Links & Redirect | M1 | Phase 1 | `2.7` |
| **3** | Async Click Ingestion | M2 | Phases 1–2 | `3.4` |
| **4** | Analytics, Rollups & Exports | M3 + M4 | Phases 1–3 | `4.6` |
| **5** | Kubernetes Platform Deployment | M6 | Phases 1–4 | `5.9` |
| **6** | Observability & Logging Pipeline | M5 | Phases 1–5 (kind cluster from 5.1) | `6.6` |
| **7** | Hardening, Resilience, Load & Release Readiness | M7 | Phases 1–6 | `7.7` |

**Dependency ordering rules applied (ADR-0004):**

1. **Cluster before manifests:** kind cluster, ingress-nginx, and metrics-server are provisioned in `5.1` before any Kubernetes workload manifests are written/applied in `5.2+`.
2. **Observability before chaos/load drills:** the logging pipeline is fully verified in Phase 6 before failure-injection (`7.2`), chaos/statelessness (`7.3`), security egress tests (`7.4`), and k6 load tests (`7.5`).
3. **Handoff M5/M6 reorder:** handoff M5 (logging pipeline) originally precedes M6 (Kubernetes). Because Fluent Bit/Elasticsearch/Kibana acceptance requires a running cluster, the cluster/platform phase is executed first (as Phase 5) and the logging pipeline second (as Phase 6). App-side logging is still implemented from Phase 1/2 onward (`logging_config.py`, request-id middleware, Celery contextvar). Same total scope, stronger dependency honesty.
4. **Resilience checks split from platform bring-up:** handoff M6 acceptance items that require killing pods/rolling updates under load are deferred to `7.3` so they happen with observability active. Phase 5's gate still proves a fresh kind deployment serves the full API flow.

```mermaid
flowchart LR
    P1[Phase 1 Foundation] --> P2[Phase 2 API/Auth/Redirect]
    P2 --> P3[Phase 3 Async Clicks]
    P3 --> P4[Phase 4 Analytics/Rollups/Exports]
    P4 --> P5[Phase 5 Kubernetes Platform]
    P5 --> P6[Phase 6 Observability Pipeline]
    P6 --> P7[Phase 7 Hardening/Load/Release]
```

---

## 2. Phase-level scope and exit criteria

### Phase 1 — Foundation & Local Development Stack (handoff M0)

**Scope:** preflight and host capacity baseline; WSL2 toolchain (Docker Engine/Compose, `uv` + Python 3.12, `make`); project metadata and quality tooling; FastAPI skeleton with `/` and `/healthz`; multi-stage non-root container image; local compose stack (Postgres, Redis, MinIO + bucket init, API); Makefile/scripts; GitHub Actions CI baseline; phase gate evidence.

**Exit criteria (all must hold):**
- `bash scripts/preflight.sh` exits 0 on the canonical WSL2 environment and `docs/evidence/1.1-preflight.md` records capacity decision.
- `uv sync --frozen`, `uv run ruff check .`, `uv run mypy app`, `uv run pytest -q` pass from a clean checkout.
- `docker build -f deploy/docker/Dockerfile -t hoprelay:local .` succeeds; runtime image is < 250 MB, runs as non-root, and `/healthz` returns `{"status":"ok"}` inside the container.
- `make dev-up` brings up Postgres, Redis, MinIO (with private `reports` bucket), and API; `curl -fsS http://localhost:8000/healthz` succeeds; `make dev-down` tears down cleanly.
- CI workflow runs lint, type-check, tests, and image build without pushing to a registry.
- Gate evidence `docs/evidence/1.9-phase-1-gate.md` exists.

**Non-goals for this phase:** no auth/domain endpoints, no Celery workers/Beat, no Alembic migration, no Kubernetes manifests.

---

### Phase 2 — Core API, Auth, Links & Redirect (handoff M1)

**Scope:** SQLAlchemy models + initial Alembic migration (handoff schema plus additive rollup-dimension tables per ADR-0010); DB/Redis/logging/error-envelope platform plumbing; `/readyz` and `/startupz`; auth lifecycle (register/login/refresh rotation/logout revocation); link create/list/get/patch; Redis cache-aside redirect with 404/410; rate limiting on create and redirect; unit/API tests with ≥ 80% coverage on `app/api` and `app/services`.

**Exit criteria:**
- `make migrate` (Alembic `upgrade head`) runs cleanly against local Postgres from an empty database; `alembic downgrade base` then `upgrade head` also succeeds.
- Register → login → refresh (old refresh rejected) → logout (access revoked) works; refresh tokens and revocations live in Redis only.
- Register/login → create link → `GET /{code}` returns `302 Location: <original_url>`; second redirect is served from Redis (`link:{code}` present); no synchronous Postgres write occurs in the redirect path.
- Unknown code → 404; inactive/expired code → 410; 11th anonymous create within a minute → 429 with `Retry-After` and error envelope.
- `/healthz` 200 always (process only); `/readyz` 200 with Postgres+Redis up and 503 when either is down; `/startupz` reflects migration state.
- `uv run pytest -q` passes; coverage on `app/api` and `app/services` ≥ 80%.
- Gate evidence `docs/evidence/2.7-phase-2-gate.md` exists.

**Non-goals:** no Celery, no click persistence, no stats/rollup/export (endpoints may return 404/not-yet-implemented only if not part of M1 contract; do not stub product behavior).

---

### Phase 3 — Async Click Ingestion (handoff M2)

**Scope:** Celery app with broker/result DBs, task base class propagating `request_id`; idempotent `record_click` task with retry/backoff; redirect enqueue with `click_id` (UUID), `clicked_at`, `ip_hash`, user agent, referrer; broker-failure degradation (log error, still 302); worker service in compose; tests for idempotency and retry.

**Exit criteria:**
- Each valid redirect produces exactly one `click_events` row once the worker processes it.
- Re-running `record_click` with the same `click_id` leaves exactly one row (idempotent).
- Simulated `OperationalError` triggers bounded retries (`max_retries=3`, backoff).
- With Redis broker unreachable, redirect still returns 302 and logs an error containing `request_id` and `short_code` (no raw IP).
- Worker logs carry the same `request_id` as the API redirect log line.
- Redirect p99 remains < 150 ms locally with worker running under the smoke measurement in `scripts/smoke-clicks.sh`.
- Gate evidence `docs/evidence/3.4-phase-3-gate.md` exists.

**Non-goals:** no stats endpoint, rollup job, Beat schedule, MinIO usage, or exports.

---

### Phase 4 — Analytics, Rollups & Exports (handoff M3 + M4)

**Scope:** analytics service and cached `/stats` endpoint; `rollup_daily_clicks` task (advisory try-lock, affected-day recomputation, dimension rollups, cached count, watermark, `rolled_up_at`); Beat schedule every 300 s; MinIO storage wrapper with split internal/public endpoints (ADR-0016); `export_report` task and export endpoints; tests.

**Exit criteria:**
- After N redirects processed by the worker and one rollup run, `/api/v1/links/{code}/stats` reports `total_clicks == N` with correct `daily` and top referrer/country lists; response cached for 60 s (`stats:{code}`).
- Running the rollup twice produces identical counts (no double counting); two concurrent invocations result in one work run and one skip/wait (advisory lock).
- Beat container starts and schedules `rollup_daily_clicks` every 300 s (`beat_schedule` verified; a live scheduled tick verified in compose).
- `POST /api/v1/links/{code}/export` → `202 {task_id}`; polling `GET /api/v1/exports/{task_id}` reaches `success` with a 1-hour presigned `download_url`; downloading it yields a CSV with header + one row per rollup day; object exists at `reports/exports/{code}/{task_id}.csv`; presigned URLs never appear in logs.
- Gate evidence `docs/evidence/4.6-phase-4-gate.md` exists.

**Non-goals:** no Kubernetes manifests yet; no GeoIP lookups (country nullable by ADR-0009); no custom aliases.

---

### Phase 5 — Kubernetes Platform Deployment (handoff M6)

**Scope:** single-node kind cluster + ingress-nginx + metrics-server; base namespace/ConfigMap/Secret template/ServiceAccounts; in-cluster dev backing services (Postgres, Redis, MinIO + bucket init) with PVCs sized for the 8 GB host profile; image build/`kind load` workflow; migration Job; API/worker/Beat Deployments with probes, lifecycle, PDB, HPA, topology spread, NetworkPolicies; worker CPU-HPA fallback (KEDA is stretch `ST.1`); API Ingress; ordered `scripts/dev-up.sh` / `scripts/dev-down.sh`; kind end-to-end API flow.

**Exit criteria:**
- `./scripts/dev-up.sh` from a clean machine state produces a kind cluster where all workloads in namespace `hoprelay` are Ready and `curl --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz` returns 200.
- Migration Job completes before API rollout; API Deployment runs 2 replicas, non-root, read-only root FS, `/tmp` emptyDir, `preStop` 5 s, `terminationGracePeriodSeconds: 30`, PDB `minAvailable: 1`, HPA 2–10 on CPU 70%.
- Beat runs exactly 1 replica with `strategy: Recreate`; worker consumes tasks.
- Full API flow works through Ingress inside kind: register → login → create link → redirect → `click_events` row → rollup (manual task call or Beat tick) → stats → export → CSV download via reachable presigned endpoint.
- NetworkPolicies exist for API, worker, Beat, and backing services; unexpected egress is denied (formal verification in `7.4`).
- `./scripts/dev-down.sh` removes the `hoprelay` namespace resources cleanly; `kind delete cluster --name hoprelay` removes the cluster.
- Gate evidence `docs/evidence/5.9-phase-5-gate.md` exists. Pod-kill/rolling-update chaos items from handoff M6 are explicitly deferred to `7.3`.

**Non-goals:** no Elasticsearch/Kibana/Fluent Bit yet (Phase 6); no production cloud provisioning/Terraform; no KEDA dependency (stretch); no Helm/Argo CD (stretch).

---

### Phase 6 — Observability & Logging Pipeline (handoff M5)

**Scope:** log-contract/redaction audit; Elasticsearch 8 + Kibana 8 dev manifests (plain manifests, ES 512 MB heap, single node, dev-only security posture per ADR-0007); Fluent Bit DaemonSet + ConfigMap + RBAC (`kubernetes` filter, `es` output, daily index `hoprelay-logs-%Y.%M.%D`); ILM policy (hot 7d → warm 30d → delete 90d), index template, Kibana data view and saved searches; end-to-end correlation and ES-outage isolation verification; scripts/runbook/evidence.

**Exit criteria:**
- Pods log one JSON object per line to stdout with mandatory fields `timestamp`, `level`, `service`, `logger`, `message`, `request_id` (+ `task_id` in workers, `short_code` where relevant); malformed inbound `X-Request-ID` is regenerated; API response carries `X-Request-ID`.
- Fluent Bit DaemonSet is Ready on all nodes and ships namespace `hoprelay` logs to `hoprelay-logs-*` indices in Elasticsearch.
- One redirect produces API and worker log documents in Elasticsearch/Kibana sharing the same `request_id`; `service` distinguishes `api` / `worker` / `beat`.
- ILM policy/template and Kibana data view + saved searches exist (verified through ES/Kibana APIs).
- Spot-check shows no passwords, JWTs, refresh tokens, raw IPs, authorization headers, or presigned URL query strings in any log line.
- Scaling Elasticsearch to 0 / stopping it does **not** break redirects (app logs to stdout only); restoring ES resumes shipping.
- `./scripts/dev-up.sh` includes logging components in order; `docs/RUNBOOK.md` has real Kibana queries; gate evidence `docs/evidence/6.6-phase-6-gate.md` exists.

**Non-goals:** no app → Elasticsearch calls; no production Elastic Cloud/ECK operator (stretch `ST.6`); no Prometheus/Grafana (stretch `ST.5`).

---

### Phase 7 — Hardening, Resilience, Load & Release Readiness (handoff M7)

**Scope:** integration test suite; failure-injection drills/tests; statelessness and chaos drills on kind (pod kill mid-load, rolling update, Beat singleton, worker scaling, duplicate task/rollup idempotency); security hardening/audit (`pip-audit`, non-root/read-only verification, NetworkPolicy egress checks, rate limits); k6 load test (1,000 RPS for 5 min redirect hot path with NFR-3 thresholds); CI finalization; documentation completion (README, OpenAPI, known limitations, `visibility_timeout`, idempotency guarantees); final acceptance audit and execution report; release tag.

**Exit criteria:**
- Integration test suite covers create → redirect → rollup → stats → export against running backing services and is green in CI.
- Failure-injection results recorded: Redis down → redirect falls back to Postgres (302 preserved) and enqueue failure logged; Postgres down → `/readyz` fails and pod leaves Service endpoints; Elasticsearch down → serving unaffected.
- Every statelessness checklist item (handoff §9) is checked with evidence; killing an API pod mid-request under sustained load yields no 502s, no lost clicks, and full recovery; rolling update with a new pinned image tag causes zero failed requests; Beat replica count remains 1 across rollout; worker scales to 3 and back.
- Security pass: containers non-root with read-only root FS; no secrets in image or logs; `pip-audit` clean (or documented accepted risk); NetworkPolicies block unexpected egress; rate limits verified.
- k6 load test at 1,000 RPS for 5 minutes meets NFR-3 thresholds (`p99 < 50 ms` Redis-hit path, `p99 < 150 ms` Postgres-miss path as specified in the k6 scenarios) with zero unexpected errors; summary exported to evidence. Thresholds are never weakened to force a pass; if the host cannot meet them after optimization, the gap is documented as a release blocker/risk.
- CI green (lint, types, unit + integration tests, image build, audit); README enables clone → running on kind in < 30 min; system acceptance criteria (handoff §18) mapped 1:1 to evidence in `docs/evidence/7.7-final-acceptance.md`; changelog updated; tag `v1.0.0` created after green gate.

**Non-goals:** no v2 features; no optional advanced infrastructure unless explicitly requested (stretch only).

---

## 3. Explicit non-goals (v1, overall)

- Multi-tenant organizations/teams, custom domains, billing/payments, link A/B testing/targeting, real-time streaming dashboards.
- User-facing frontend beyond minimal `/` landing page; OAuth/MFA; custom short codes (v2); QR codes; link preview scraping; hard delete of links.
- Multi-region deployment; paid GeoIP accuracy (country nullable); production cloud accounts/provisioning and cloud spend.
- Mandatory service mesh, Vault/External Secrets, Argo CD, Helm, ECK operator, KEDA, or Prometheus/Grafana — all stretch goals below.

See handoff §2, §3 (Out of Scope), and §20 (defaults locked in ADR-0009).

---

## 4. Stretch goals (non-blocking)

Stretch workstreams are **not required** for the v1 Definition of Done and must never block phase gates. Each has an ID (`ST.*`) and a self-contained mini-spec in `docs/EXECUTION_PLAN.md` §Stretch.

| ID | Stretch item | Why deferred | Trigger to attempt |
|---|---|---|---|
| ST.1 | KEDA `ScaledObject` for worker on Redis `celery` list length (handoff S14, P2) | P2 scope; fallback worker HPA on CPU shipped in `5.6` | Phase 7 green and KEDA installable with pinned version |
| ST.2 | Argo CD GitOps (Kustomize overlays, migrate Job as sync hook) | v1 uses ordered raw manifests + scripts (ADR-0002) | Post-v1 after `7.7` |
| ST.3 | External Secrets Operator / Vault integration | v1 dev Secret generator; no production secret manager | Post-v1 production track |
| ST.4 | Service mesh (mTLS, telemetry) | Not required by any NFR; adds operational weight | Only on explicit request |
| ST.5 | Prometheus metrics + Grafana dashboards/alerts | Handoff uses logs + Kibana; no metrics endpoint mandated | Post-v1; after Phase 7 |
| ST.6 | ECK operator or managed-cloud overlays (Terraform for RDS/ElastiCache/S3/Elastic Cloud) | No cloud account/budget; v1 proven on kind | When a cloud target is chosen |
| ST.7 | Multi-cluster / multi-region | Explicit non-goal v1 | Future product decision |
| ST.8 | v2 product features: custom aliases, QR codes, GeoIP MaxMind, real-time dashboards | Explicit v1 non-goals | Product prioritization |
| ST.9 | RS256 JWT for external verification (Q3 alternative) | HS256 accepted default | If external token verifiers appear |
| ST.10 | Helm chart packaging | Raw manifests + scripts simpler for v1 | If distribution requires it |

---

## 5. Cross-cutting risks and mitigations

Inherited from handoff §19 (R1–R12) plus planning-time risks identified in this repository. Full context in `docs/DECISIONS.md` / `docs/ARCHITECTURE.md`.

| ID | Risk | Mitigation / plan hook |
|---|---|---|
| R1 | Click loss if Redis broker is down at enqueue | Log error with `request_id`, still redirect 302; accepted degraded mode; verified in `3.3`/`7.2` |
| R2 | Task redelivery after `visibility_timeout` (3600 s) | Tasks short & idempotent; documented in `3.1`/`7.6` |
| R3 | Duplicate Beat after rollout | `replicas: 1`, `strategy: Recreate`, advisory lock in rollup (`4.2`, `5.6`, `7.3`) |
| R4 | Postgres hot path if Redis fails | Cache-aside fallback works; fail-open rate limit/cache (ADR-0011); verified `7.2` |
| R5 | In-cluster ES heavy on kind | ES heap 512 MB, single node, replicas 0; trimmed host profile (ADR-0003/0007) |
| R7 | 502s during graceful shutdown | `preStop` sleep 5 s + readiness + grace 30 s; verified `7.3` |
| R11 | KEDA unavailable | Worker HPA CPU fallback in `5.6`; KEDA stretch `ST.1` |
| R13 (new) | 8 GB host can be exhausted running compose + kind + ES simultaneously | Never run compose full stack and kind together; WSL2 memory profile; resource requests/limits; `scripts/dev-down.sh` |
| R14 (new) | Presigned MinIO URL uses cluster-internal `minio:9000`, unreachable from client | Split `MINIO_PUBLIC_ENDPOINT` (ADR-0016); local port mapping/port-forward; verified in `4.5`/`5.9` |
| R15 (new) | `stats` top referrers/countries need pre-aggregated source (not in handoff schema) | Additive rollup dimension tables + affected-day recompute (ADR-0010); verified `4.1`/`4.2` |
| R16 (new) | Redirect rate limit threshold unstated vs. 1k RPS load test | Configurable `RATE_LIMIT_REDIRECT_PER_IP` default 6000/min; explicit load-test override procedure documented (ADR-0011, `7.5`) |
| R17 (new) | Client IP behind ingress is ingress pod IP unless proxy headers trusted | Configure uvicorn proxy headers / trusted proxy setting; verify client IP extraction in `5.7`; spoof test in `7.4` |

---

## 6. Change control

- Any deviation from the handoff, this roadmap, or the execution plan must be recorded as an ADR in [`docs/DECISIONS.md`](docs/DECISIONS.md) and reflected in `CHANGELOG.md` in the same change.
- Scope added mid-phase goes to Stretch or a new product decision — never silently into a gate.
- Phase gates may not be waived by weakening assertions, thresholds, or evidence requirements (`AGENTS.md`).
