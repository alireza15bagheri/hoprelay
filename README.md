# HopRelay — Stateless URL Shortener with Click Analytics

**Repository:** `hoprelay` · **Product name:** HopRelay · **Handoff version:** 1.0
**Status:** Planning baseline complete; steps `1.1`–`1.6` complete (toolchain, project scaffold, FastAPI skeleton with `/` landing and `/healthz`, multi-stage non-root container image, local compose stack with Postgres/Redis/object storage/API) — **no domain endpoints yet** (next executable step: `1.7` in [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md)).

HopRelay is a production-grade URL shortener with asynchronous click analytics, designed from day one as a **completely stateless application tier** on Kubernetes. It is both a working product and a portfolio reference implementation of cloud-native architecture: stateless Deployments, externalized state, async task processing, structured log shipping, graceful lifecycle handling, and evidence-backed operational readiness.

---

## Executive portfolio overview

| Capability | What it demonstrates |
|---|---|
| Shorten + redirect (`GET /{code}`) | Redis cache-aside hot path with PostgreSQL fallback, p99-latency focus, strict separation of read/write paths |
| Async click ingestion | Celery workers + Redis broker, idempotent `click_events` inserts keyed by `click_id`, retry/backoff, at-least-once delivery |
| Analytics + rollups | Celery Beat scheduled daily rollups with advisory-lock safety, watermarks, idempotent recomputation, cached stats endpoint |
| CSV exports | Celery task writes to MinIO; presigned download URLs with 1-hour TTL; no pod-local state |
| Observability | JSON logs to stdout with `request_id` correlation, Fluent Bit DaemonSet → Elasticsearch → Kibana, ILM retention |
| Stateless Kubernetes platform | API/worker/beat from one image, probes, `preStop` drain, PDB, HPA, migrations as a Job, NetworkPolicies, non-root/read-only root FS |
| Delivery discipline | Dependency-ordered execution plan, ADR log, evidence-backed phase gates, runbook, postmortem templates, deterministic verification |

### Architecture summary

```
                         ┌────────────────────┐
        Client ─────────►│      Ingress       │
                         └─────────┬──────────┘
                                   ▼
                         ┌────────────────────┐        cache / rate limits / refresh tokens
                         │  API pods (N≥2)    │◄──────────────────────────────┐
                         │  FastAPI, stateless│                               │
                         └───┬──────┬──────┬──┘                               │
                             │      │      │                                  │
              durable state  │      │      │ enqueue tasks                    │
                             ▼      │      └───────────────► Redis (broker DB 1, results DB 2, cache/state DB 0/3)
                    ┌─────────────┐ │
                    │ PostgreSQL  │ │ presigned downloads
                    │ (system of  │ ▼
                    │  record)    │ MinIO `reports` bucket
                    └──────▲──────┘
                           │
                  ┌────────┴────────┐      ┌───────────────┐
                  │ Celery workers  │◄─────│ Celery Beat   │ (replicas: 1, Recreate)
                  │ (N≥1)           │      │ every 300s    │
                  └────────┬────────┘      └───────────────┘
                           │ writes rollups, click_events, exports
   stdout JSON logs ──► Fluent Bit DaemonSet ──► Elasticsearch ──► Kibana
```

The app tier (API, workers, Beat) holds **zero authoritative state**: no PVCs, no session memory, no local files as source of truth, no in-process schedulers. PostgreSQL, Redis, MinIO, and Elasticsearch are the stateful backing services and run outside the app pods. See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for layer, data-boundary, and trust-boundary detail.

### Tech stack (pinned baseline)

| Layer | Choice |
|---|---|
| Language / runtime | Python 3.12 (managed with `uv`), single Docker image for API / worker / Beat |
| Web / data | FastAPI, Pydantic v2, SQLAlchemy 2.x (sync), Alembic, psycopg |
| Auth | JWT HS256 access tokens (15 min) + rotating refresh tokens in Redis (7 days), bcrypt password hashing |
| Async | Celery 5.x, Redis broker (DB 1) and result backend (DB 2) |
| Backing services | PostgreSQL 16, Redis 7, MinIO (S3 API), Elasticsearch 8, Kibana 8 |
| Orchestration | Kubernetes on single-node `kind` locally (WSL2 Ubuntu on this Windows host); ingress-nginx; HPA; KEDA as stretch goal |
| Observability | `python-json-logger` stdout JSON, Fluent Bit DaemonSet, Elasticsearch ILM, Kibana saved searches |
| Testing / CI | pytest, ruff, mypy, pre-commit, pip-audit, k6 load tests, GitHub Actions |

Exact version pins, no-`:latest` policy, and host constraints are recorded in [`docs/DECISIONS.md`](docs/DECISIONS.md) and enforced by [`AGENTS.md`](AGENTS.md).

### Non-goals (v1)

- Multi-tenant organizations, custom domains per user, billing/payments.
- Link A/B testing, targeting rules, real-time streaming dashboards.
- User-facing UI beyond a minimal HTML landing page (`/`) linking to OpenAPI docs at `/docs`.
- Advanced auth (OAuth social login, MFA); custom short aliases (v2); QR codes; link preview scraping; hard-delete of links (soft-deactivate only).
- Multi-region deployment, service mesh, Vault, Argo CD, Helm chart, or managed-cloud provisioning in the v1 Definition of Done — these are **stretch goals only** (`ST.*` in [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md)).

---

## Planning documents

| Document | Purpose |
|---|---|
| [`ROADMAP.md`](ROADMAP.md) | Phase-level scope, dependency order, exit criteria, non-goals, stretch goals |
| [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md) | Step-by-step work queue (`1.1` … `7.7`): goal, prerequisites, artifacts, exact verification, rollback, doc updates |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Layer/component diagram, stateful data boundaries, trust boundaries, schema and env contracts |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | ADR index and accepted/provisional defaults (hardware profile, cluster, budget, frontend, layout, gap resolutions) |
| [`docs/RUNBOOK.md`](docs/RUNBOOK.md) | Starter operational runbook: health/readiness checks, bring-up order, recovery/rollback placeholders |
| [`docs/POSTMORTEMS/`](docs/POSTMORTEMS/README.md) | Postmortem index + template with MTTR fields |
| [`docs/evidence/`](docs/evidence/README.md) | Evidence convention and acceptance gate index (one artifact set per gate) |
| [`AGENTS.md`](AGENTS.md) | AI coding guardrails and daily step protocol |
| [`CHANGELOG.md`](CHANGELOG.md) | Keep a Changelog baseline (`[Unreleased]`) |
| [`LICENSE`](LICENSE) | Repository license |

Source handoff: `E:\projects\HopRelay.md` (v1.0, "Ready for execution"); product and scope requirements remain authoritative where this documentation is silent.

---

## Target repository layout

Planning docs live at the repository root alongside the code layout defined in handoff §14 (the handoff's `hoprelay/` wrapper is mapped to this repo root):

```
hoprelay/
├── README.md, ROADMAP.md, AGENTS.md, CHANGELOG.md, LICENSE
├── docs/                         # architecture, execution plan, ADRs, runbook, postmortems, evidence
├── app/                          # FastAPI app, config, db, redis, logging, celery_app, models, schemas, api, services, tasks, utils
├── migrations/                   # Alembic env + versions
├── tests/                        # unit + integration + failure-injection tests
├── deploy/
│   ├── docker/Dockerfile
│   ├── compose/docker-compose.dev.yml
│   └── k8s/                      # base, api, worker, beat, migrate Job, backing, logging, ingress, kind
├── loadtest/                     # k6 redirect scenarios
├── scripts/                      # preflight, smoke, build/load, dev-up/dev-down, drills, acceptance checks
├── .github/workflows/ci.yml
├── pyproject.toml, uv.lock, .python-version, alembic.ini
├── .env.example, .dockerignore, .gitignore, .editorconfig, .pre-commit-config.yaml
└── Makefile
```

---

## Quickstart / bring-up flow (target contract — placeholder until implemented)

> **Not executable yet.** These commands are the target contract that later plan steps create and verify; step IDs show where each becomes available. Docker is not yet installed on this host — see step `1.1`/`1.2`.

**Local development stack (compose — Phase 1 onward):**

```bash
# Step 1.6 compose stack exists; make targets arrive in step 1.7
# Starts postgres, redis, minio, minio-init and api
make dev-up
curl -fsS http://localhost:8000/healthz   # expects {"status":"ok"}
make migrate                              # available after step 2.1
make test lint
make dev-down
```

**Kubernetes on kind (Phase 5 onward, logging pipeline in Phase 6):**

```bash
# After step 5.8/6.6: provisions kind + ingress-nginx + backing + migrate Job + app + logging
./scripts/dev-up.sh
curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz
./scripts/dev-down.sh
```

**Documentation entry points:** OpenAPI `/docs` and `/openapi.json`; operator procedures in [`docs/RUNBOOK.md`](docs/RUNBOOK.md); acceptance evidence in [`docs/evidence/`](docs/evidence/README.md).

- **Already present:** repository initialized on `main`, remote `origin` → `git@github.com:alireza15bagheri/hoprelay.git`, SSH key registered for pushes, initial commit (`LICENSE`).
- **Not yet provisioned (owned by execution steps):** Docker Engine/Compose, `make`, `kind`/`kubectl`, `k6`, Python 3.12 via `uv` inside WSL2 Ubuntu (`1.2`, `5.1`, `7.5`); Windows-side Python is 3.15 and is **not** used.

### Reading order for a new engineer

1. This file (overview & doc map) → 2. [`ROADMAP.md`](ROADMAP.md) → 3. [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) → 4. [`docs/DECISIONS.md`](docs/DECISIONS.md) → 5. [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md) step `1.1`.
2. For operations context see [`docs/RUNBOOK.md`](docs/RUNBOOK.md); for incident learning process see [`docs/POSTMORTEMS/README.md`](docs/POSTMORTEMS/README.md).

---

## Definition of done (summary)

v1 is accepted only when all P0/P1 scope items are implemented, the statelessness checklist (handoff §9) and system acceptance criteria (handoff §18) are demonstrated with evidence on a fresh kind cluster, CI is green, and a second engineer can go from clone → running on kind in under 30 minutes. See [`ROADMAP.md`](ROADMAP.md) and step `7.7` for the audit procedure.
