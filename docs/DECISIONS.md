# Architecture Decision Records (ADRs)

**Last updated:** 2026-12-31 (Step 1.5 ADR-0018, Step 1.6 ADR-0019)
**Status legend:** **Accepted** = inherited mandate/default from handoff `HopRelay.md` v1.0 or owner correction · **Provisional** = explicit default locked by this planning run because the handoff leaves it unstated; change requires a new/updated ADR before affected steps execute.

> Rule: no implementation step may silently deviate from these decisions. New decisions append a new ADR (`ADR-0018+`) and update [`CHANGELOG.md`](../CHANGELOG.md). Handoff sections remain authoritative where not superseded here.

---

## Index

| ADR | Title | Status | Primary handoff refs |
|---|---|---|---|
| [0001](#adr-0001--scope-baseline-statelessness-invariant-and-auth-defaults) | Scope baseline, statelessness invariant, and auth defaults | Accepted | §2, §4 FR-1, §5 C1–C6, §20 Q3 |
| [0002](#adr-0002--repository--deployment-layout-gitops-deferred) | Repository & deployment layout; GitOps deferred | Provisional | §14, §21 |
| [0003](#adr-0003--local-cluster--host-capacity-profile) | Local cluster & host capacity profile | Provisional | §5 A1/A2, §15, §19 R5 |
| [0004](#adr-0004--phase-sequencing-and-reorder-of-handoff-m5m6) | Phase sequencing and reorder of handoff M5/M6 | Provisional | §16, §17 M5/M6, §18 |
| [0005](#adr-0005--productioncloud-target-budget-and-image-registry) | Production/cloud target, budget and image registry | Provisional | §5 A1/A2, §16 M6, §21 |
| [0006](#adr-0006--ingress-controller-and-local-hostnames) | Ingress controller and local hostnames | Provisional | §7, §15 |
| [0007](#adr-0007--observability-stack-packaging-and-dev-only-security-posture) | Observability stack packaging and dev-only security posture | Provisional | §5 A2, §7, §15, §17 M5, §19 R5 |
| [0008](#adr-0008--redis-logical-database-assignment--key-ownership) | Redis logical database assignment & key ownership | Provisional | §7, §8.2, §13 |
| [0009](#adr-0009--product-defaults-q1q12-accepted) | Product defaults Q1–Q12 accepted | Accepted defaults | §20 Q1–Q12 |
| [0010](#adr-0010--analytics-rollup-schema-extension-semantics-and-export-metadata) | Analytics rollup schema extension, semantics and export metadata | Provisional | §4 FR-5/FR-6/FR-7, §8.1, §11 |
| [0011](#adr-0011--redirect-failure-semantics-rate-limit-default-and-client-ip-trust) | Redirect failure semantics, rate-limit default and client-IP trust | Provisional | §4 FR-2/FR-3/FR-8, §13, §19 R1/R4 |
| [0012](#adr-0012--toolchain-packaging-and-cross-platform-command-policy) | Toolchain, packaging and cross-platform command policy | Provisional | §7, §17 M0/M7 |
| [0013](#adr-0013--link-ownership-and-authorization-rules) | Link ownership and authorization rules | Provisional | §10 |
| [0014](#adr-0014--secrets-management-v1) | Secrets management in v1 | Provisional | §13, §19 R9 |
| [0015](#adr-0015--privacy-hashing-time-and-logging-redaction) | Privacy, hashing, time and logging redaction | Provisional | §4 FR-2/NFR-5/NFR-6, §12 |
| [0016](#adr-0016--minio-internal-vs-public-endpoint-for-presigned-urls) | MinIO internal vs public endpoint for presigned URLs | Provisional | §4 FR-7, §13, §17 M4 |
| [0017](#adr-0017--product-and-identifier-naming-standardized-on-hoprelay) | Product and identifier naming standardized on HopRelay | Accepted (owner correction) | §1, §8, §12, §13, §14 |
| [0018](#adr-0018--minimal-runtime-image-assembled-from-pinned-python-base) | Minimal runtime image assembled from pinned Python base | Provisional | NFR-8, §7 container row |
| [0019](#adr-0019--local-dev-object-storage-uses-maintained-minio-compatible-silo-image) | Local-dev object storage uses maintained MinIO-compatible Silo image | Provisional | §7 stack, §13 env, §17 M0 |

---

## ADR-0001 — Scope baseline, statelessness invariant, and auth defaults

- **Status:** Accepted (handoff, 2026-12-24)
- **Context:** Handoff v1.0 defines product scope S1–S14, hard constraints C1–C6, non-goals, and technical stack. Auth signing algorithm is open question Q3 with a stated default.
- **Decision:**
  - Build **HopRelay** as specified by handoff §2–§18; no product scope additions or removals without a new ADR.
  - The application tier (API + Celery worker + Celery Beat) is **strictly stateless** (C1). State lives only in PostgreSQL, Redis, MinIO, Elasticsearch (log sink). Single Docker image runs all three commands (C5).
  - Auth defaults per Q3/handoff §7: JWT `HS256` access tokens (15 min TTL) signed with `JWT_SECRET`; refresh tokens stored in Redis with 7-day TTL and rotated on every refresh; logout revokes the access-token `jti` in Redis until expiry; passwords hashed with bcrypt (`passlib[bcrypt]`) and minimum length 12.
  - Mandated stack is fixed: Python 3.12, FastAPI, SQLAlchemy 2.x sync, Alembic, Pydantic v2, Celery 5.x, Redis 7, PostgreSQL 16, MinIO, Fluent Bit, Elasticsearch 8, Kibana 8.
- **Consequences:** Any proposal to add caching layers, in-pod schedulers, local-disk state, or alternate datastores requires an ADR and is out of v1 unless in Stretch.
- **Refs:** handoff §2, §3, §4, §5, §7, §20 Q3.

---

## ADR-0002 — Repository & deployment layout; GitOps deferred

- **Status:** Provisional (default locked)
- **Context:** Handoff §14 shows a `hoprelay/` root wrapper with `app/`, `deploy/`, etc. The actual GitHub repo is `alireza15bagheri/hoprelay` with this repo root already containing planning docs. Handoff does not mandate Helm/Argo CD; §17 M6 describes raw manifests applied by scripts.
- **Decision:**
  - Treat `E:\projects\hoprelay` (git root) as the project root; do **not** create a nested `hoprelay/` directory. Planning docs live in root (`README.md`, `ROADMAP.md`, `AGENTS.md`, `CHANGELOG.md`) and `docs/`; implementation paths follow handoff §14 exactly at root (`app/`, `migrations/`, `tests/`, `deploy/`, `scripts/`, `pyproject.toml`, `alembic.ini`, `Makefile`, `.env.example`, etc.) plus `loadtest/` and `.github/workflows/`.
  - Deployment artifacts are **raw Kubernetes YAML manifests** under `deploy/k8s/` grouped per handoff §14 (`base/`, `api/`, `worker/`, `beat/`, `backing/`, `logging/`, `ingress/`, `kind/`), applied in a documented order by `scripts/dev-up.sh`. `migrate-job.yaml` is applied/run before API rollout (Q10 default).
  - No Helm, Kustomize, or Argo CD in the v1 Definition of Done; GitOps/Helm are Stretch (`ST.2`, `ST.10`).
- **Consequences:** Apply-order correctness is owned by scripts and the runbook, not a controller; scripts must be idempotent and tested in `5.8`/`5.9`. A future Argo CD adoption can build on the folder layout without moving files.
- **Refs:** handoff §14, §15, §17 M6, §20 Q10.

---

## ADR-0003 — Local cluster & host capacity profile

- **Status:** Provisional (based on observed host at planning time)
- **Context:** Handoff A1/A2 specifies single-node kind/k3d locally with in-cluster backing services and notes Elasticsearch is resource-heavy (R5). No hardware requirements were stated. Observed host at planning time: Windows with WSL2 Ubuntu-26.04 installed, **~7.8 GiB total RAM**, **12 logical CPUs**, **~60 GB free** on the repo volume (`E:`); Docker, `make`, `kind`, `kubectl`, `k6` were **not installed** on the Windows side; Windows-side Python was 3.15 only. Preflight on 2026-12-24 (step `1.1`, [`evidence/1.1-preflight.md`](evidence/1.1-preflight.md)) measured: Windows host physical RAM **7.76 GiB**; WSL2 VM MemTotal **5.79 GiB** + **2.0 GiB** swap; **12 logical CPUs**; **59.25 GiB free** on the repo volume; Docker CLI 29.10.2/Compose v5.8.1, kind 0.33.0, kubectl v1.37.0, git 2.53.0 present in WSL2; `make`, `k6`, `uv`, `python3.12` missing (provisioned by steps `1.2`/`7.5`); `%UserProfile%\.wslconfig` present with `[wsl2] memory=6GB` (file mtime 2026-12-23; corrected during step `1.2`, see [`evidence/1.2-toolchain.md`](evidence/1.2-toolchain.md)).
- **Decision:**
  - Canonical local execution environment: **WSL2 Ubuntu-26.04**, single-node **kind** cluster named `hoprelay` (k3d allowed only as fallback if kind cannot run), Docker Engine/Compose accessible from that distro.
  - Minimum supported dev profile (enforced by `scripts/preflight.sh` in `1.1`): Linux/WSL2 x86_64, **≥ 7.5 GiB RAM visible**, **≥ 4 logical CPUs**, **≥ 40 GB free disk** on the repo volume. Below this = FAIL (hard blocker). On WSL2, "RAM visible" is evaluated against Windows host physical RAM (`Win32_ComputerSystem.TotalPhysicalMemory`) because the WSL2 VM exposes a configurable subset; WSL2 VM MemTotal is reported separately for `.wslconfig` planning. Preflight 2026-12-24 decision: **PASS WITH RISKS**.
  - Capacity mitigations for this 8 GB host: `%UserProfile%\.wslconfig` is in place with `memory=6GB` (step `1.2` evidence); recommended additions (documented in evidence, not auto-edited) are `processors=8` and `swap=4GB`; run either the compose dev stack **or** the kind cluster, never both full stacks at once; ES heap capped at 512 MB with single node/replicas 0; resource requests/limits on every workload; MinIO/Postgres/Redis single-replica dev StatefulSets; trimmed host profile is "PASS WITH RISKS".
  - Production capacity/cluster sizing is not designed in v1 (ADR-0005).
- **Consequences:** Load-test results (`7.5`) reflect this constrained single-node host; thresholds remain NFR-3 as written. Any host upgrade later does not require a plan change, only updated evidence.
- **Refs:** handoff §5 A1/A2, §15, §19 R5; observed host outputs 2026-12-24; [`evidence/1.1-preflight.md`](evidence/1.1-preflight.md), [`evidence/1.2-toolchain.md`](evidence/1.2-toolchain.md).

---

## ADR-0004 — Phase sequencing and reorder of handoff M5/M6

- **Status:** Provisional
- **Context:** Handoff milestone order is M0→M1→M2→M3→M4→M5 (logging pipeline with Fluent Bit/ES/Kibana K8s assets)→M6 (Kubernetes deployment)→M7 (hardening/chaos/load). Dependency reality: Fluent Bit/ES/Kibana manifests cannot be accepted without a cluster, and chaos/load drills must run after observability exists (per platform-architecture guardrail: cluster before manifests, observability before chaos/load).
- **Decision:** Map milestones to phases as follows: M0→Phase 1; M1→Phase 2; M2→Phase 3; M3+M4→Phase 4; **M6→Phase 5 (Kubernetes Platform Deployment)**; **M5→Phase 6 (Observability & Logging Pipeline)**; M7→Phase 7. App-side logging (`logging_config.py`, request-id middleware, Celery contextvar) is still built in Phases 1–3. Pod-kill and rolling-update chaos from handoff M6 acceptance move to `7.3` after Phase 6; Phase 5 gate covers fresh-cluster deployment and the full API flow in kind.
- **Consequences:** Same total scope and acceptance criteria; ordering documented in `ROADMAP.md` §1. No product/behavior change.
- **Refs:** handoff §16, §17, §18; [`ROADMAP.md`](../ROADMAP.md).

---

## ADR-0005 — Production/cloud target, budget and image registry

- **Status:** Provisional
- **Context:** Handoff A1/A2 names a managed production Kubernetes cluster and managed backing services as the eventual target but provides no cloud account, provider, credentials, budget, or registry; the repo was just created on GitHub. Definition of ready also asks for registry/`kind load` confirmation.
- **Decision:**
  - v1 is delivered and accepted on **local kind only**. No cloud accounts are provisioned; **cloud budget = $0**; no Terraform/cloud modules in v1 (Stretch `ST.6`).
  - Canonical image workflow: build locally with a pinned tag (`hoprelay:<git-sha>` or `hoprelay:local-<n>`), load with `kind load docker-image`; `imagePullPolicy: IfNotPresent`. No `:latest` tags anywhere.
  - CI (GitHub Actions) runs lint, type checks, tests, and `docker build` only; it does **not** require registry credentials and does not push by default. Pushing to GHCR is optional and can be enabled later without affecting the plan.
  - Production configurations (managed Postgres/Redis/S3/Elastic Cloud endpoints) are documented as env-driven targets only; deploying them is out of scope.
- **Consequences:** Acceptance evidence is tied to local kind. Reviewer can still read architecture for production mapping. No secrets/registry accounts needed to complete v1.
- **Refs:** handoff §5 A1/A2, §16 M6, §21 "Definition of ready".

---

## ADR-0006 — Ingress controller and local hostnames

- **Status:** Provisional
- **Context:** Handoff allows Traefik or nginx for Ingress but does not pick one or define local hostnames.
- **Decision:**
  - Use **ingress-nginx** (pinned release version, kind-specific provider manifest) installed in step `5.1`; install `metrics-server` (pinned) for HPA.
  - Local hostnames: API at `http://hoprelay.local` (mapped to `127.0.0.1`; commands use `curl --resolve hoprelay.local:80:127.0.0.1` to avoid requiring hosts-file edits). Kibana is accessed via `kubectl port-forward` or optional local-only host `kibana.hoprelay.local`; it is not exposed beyond the local dev cluster.
  - Kind cluster port mappings: host 80→ingress 80, 443→ingress 443; MinIO downloads use port-forward/`MINIO_PUBLIC_ENDPOINT=http://localhost:9000` during local verification (ADR-0016).
- **Consequences:** All ingress manifests target `ingressClassName: nginx`. Traefik remains an alternative but would require an ADR.
- **Refs:** handoff §7, §15, §17 M6.

---

## ADR-0007 — Observability stack packaging and dev-only security posture

- **Status:** Provisional
- **Context:** Handoff recommends ECK for test clusters but permits plain resources; R5 warns in-cluster Elasticsearch is resource-heavy on kind. Kibana access control is not specified for local dev.
- **Decision:**
  - Deploy Elasticsearch 8 and Kibana 8 as **plain StatefulSet/Deployment + Services** under `deploy/k8s/backing/` (plus PVC for ES) in Phase 6; no ECK operator in v1 (avoids CRD/operator resource overhead and offline image dependencies). ECK/managed Elastic Cloud is Stretch `ST.6`.
  - Dev/test security posture: ES single-node (`discovery.type=single-node`), `xpack.security.enabled=false`, replicas 0, heap `-Xms512m -Xmx512m` via `ES_JAVA_OPTS`, modest resource requests/limits. This is **local-dev only** and documented as such; production must use managed Elastic Cloud/ECK with TLS/auth/RBAC (never expose this dev ES/Kibana publicly).
  - Kibana is accessed via `kubectl port-forward svc/kibana 5601:5601` (or local-only host). Fluent Bit ships logs with `[FILTER] kubernetes` and `[OUTPUT] es` to `http://elasticsearch.hoprelay.svc:9200`, daily index `hoprelay-logs-%Y.%M.%D`, only namespace `hoprelay` logs.
  - ILM policy hot 7d → warm 30d → delete 90d applied to `hoprelay-logs-*`; field mappings preserve keywords for `request_id`, `level`, `service`, `task_id`, `short_code`, Kubernetes metadata.
- **Consequences:** Local stack fits 8 GB host better; security limitation is explicit and audited in `7.4` (no public exposure). Kibana saved objects created via API/Job (idempotent).
- **Refs:** handoff §5 A2, §7, §8.4, §12, §15, §19 R5.

---

## ADR-0008 — Redis logical database assignment & key ownership

- **Status:** Provisional (clarifies handoff §7/§8.2/§13)
- **Context:** Handoff tech-stack table lists Redis logical DBs `0=cache, 1=broker, 2=results, 3=rate limit/revocation`, while §13 gives `REDIS_URL=redis://redis:6379` and Celery URLs with `/1` and `/2`; §8.2 lists key patterns without all DB numbers.
- **Decision:**
  - DB 0 (`REDIS_URL`, default `redis://redis:6379/0`): cache and session/export metadata keys `link:{code}`, `stats:{code}`, `refresh:{user_id}:{token_id}`, `export:{task_id}`.
  - DB 1 (`CELERY_BROKER_URL=.../1`): Celery broker (`celery` keys).
  - DB 2 (`CELERY_RESULT_BACKEND=.../2`): Celery results (`celery-task-meta-*`, result TTL 24 h).
  - DB 3 (`REDIS_STATE_URL` derived from `REDIS_URL` by switching the path to `/3`, overridable via env if present): `ratelimit:{scope}:{identity}:{window}` and `revoked:{jti}`.
  - Key names/patterns and TTLs remain exactly as handoff §8.2 (plus `export:{task_id}` TTL 24 h from ADR-0010).
- **Consequences:** Flushing cache DB 0 does not destroy rate-limit/revocation state; auth refresh tokens in DB0 require re-login if flushed (acceptable, documented). `.env.example` documents both `REDIS_URL` and derived state behavior.
- **Refs:** handoff §7, §8.2, §11, §13.

---

## ADR-0009 — Product defaults Q1–Q12 accepted

- **Status:** Accepted defaults (handoff §20, unanswered → defaults locked)
- **Decision:** The defaults in handoff §20 are accepted for v1:

| ID | Question | Locked v1 decision |
|---|---|---|
| Q1 | Custom aliases? | **No** — generated 7-char base62 only; v2 feature |
| Q2 | Anonymous link creation? | **Yes**, stricter limit 10 creates/min per IP |
| Q3 | JWT signing? | **HS256** v1; RS256 Stretch `ST.9` |
| Q4 | SQLAlchemy mode? | **Sync** SQLAlchemy 2.x for v1 |
| Q5 | Unique visitor definition? | **Per `ip_hash` per UTC day** |
| Q6 | `click_events` retention? | **Keep 90 days** (cleanup job deferred to v2); rollups retained indefinitely |
| Q7 | GeoIP? | **Skip v1**; `country` nullable / rolled up as `'unknown'`; MaxMind is v2/Stretch `ST.8` |
| Q8 | Frontend? | **Minimal static `/` HTML page linking to `/docs`**; no SPA |
| Q9 | KEDA acceptable? | **Yes but Stretch `ST.1`** (S14 P2); worker HPA CPU fallback required in `5.6` |
| Q10 | Migrate Job trigger? | **Manual ordered apply before API rollout** via `scripts/dev-up.sh`; GitOps hook is Stretch `ST.2` |
| Q11 | Soft-delete? | **No** — `is_active=false` only; no hard delete |
| Q12 | Rollup timezone? | **UTC** day boundaries |

- **Consequences:** If the product owner answers a question differently later, update this ADR and affected steps before implementation.
- **Refs:** handoff §20, §4, §8, §10.

---

## ADR-0010 — Analytics rollup schema extension, semantics and export metadata

- **Status:** Provisional
- **Context:** (a) FR-5 requires `top_referrers` and `top_countries` in `/stats` but says stats are served from `click_daily_rollup` + `short_urls.click_count_cached`, **not** by scanning `click_events`; the handoff schema has no place to store referrer/country aggregates. (b) Exact daily `unique_visitors` cannot be maintained by summing incremental batch counts when the same `ip_hash` appears in multiple batches. (c) Export status for an unknown `task_id` is undefined; Celery returns `PENDING` for missing keys.
- **Decision:**
  - Add two **additive** rollup tables (DDL in `ARCHITECTURE.md` §3): `click_referrer_daily_rollup(short_url_id, day, referrer, click_count)` and `click_country_daily_rollup(short_url_id, day, country, click_count)`. Normalize empty/NULL referrer to `''`; NULL country to `'unknown'`.
  - Rollup algorithm: advisory **try-lock** (`pg_try_advisory_lock(constant)`); process unrolled events `clicked_at >= now() - 24h` (FR-6 window); for each affected `(short_url_id, day)` recompute `click_count`, `unique_visitors = COUNT(DISTINCT ip_hash)` and dimension counts from `click_events` for that whole (link, UTC day) and upsert; set `short_urls.click_count_cached = SUM(click_daily_rollup.click_count)` for affected links; mark processed events `rolled_up_at = now()`; update `rollup_state.last_run_at`; release lock in `finally`. If lock is unavailable, log skip and return success (no error).
  - Stats semantics: `total_clicks` from `short_urls.click_count_cached`; `daily` rows from `click_daily_rollup` (UTC days, ascending); top-level `unique_visitors` = sum of daily `unique_visitors` (documented as visitor-days); `top_referrers`/`top_countries` from dimension rollups (top 10, ordered by clicks desc then label); all cached as JSON at `stats:{code}` TTL 60 s. Stats reflect data as of the last completed rollup (handoff acceptance waits for rollup).
  - Export metadata: `POST .../export` stores `export:{task_id}` JSON `{short_code, created_at}` in Redis DB0 TTL 24 h; `GET /exports/{task_id}` returns 404 if neither metadata nor Celery result exists; otherwise maps Celery state to `pending` / `started` / `success` (+ `download_url`) / `failure`.
- **Consequences:** Schema migration `0001` includes the two extra tables; handoff tables unchanged otherwise. Rollup does scan `click_events` for affected days (background job, never request path) — bounded by 24h window and index `idx_click_events_url_time`. Documented in architecture/runbook.
- **Refs:** handoff §4 FR-5/FR-6/FR-7, §8.1, §11, §17 M3/M4.

---

## ADR-0011 — Redirect failure semantics, rate-limit default and client-IP trust

- **Status:** Provisional
- **Context:** Handoff requires (1) redirect preserves 302 with an error log when the broker is unreachable; (2) Redis outage degrades redirect to Postgres fallback; (3) S9 rate-limits create **and** redirect endpoints, but §13 defines thresholds only for create; (4) M7 load test assumes 1,000 RPS redirect from a load generator; (5) behind ingress, `request.client.host` is the ingress pod unless proxy headers are handled, affecting rate-limit identity and `ip_hash`.
- **Decision:**
  - **Fail-open on redirect dependencies:** Redis cache errors → treat as cache miss (query Postgres, log warning, attempt cache populate best-effort); rate-limit store errors → allow the request and log warning; Celery enqueue errors/timeouts → log error with `request_id`/`short_code` and still return 302. No synchronous Postgres writes in redirect.
  - **Enqueue timeouts:** configure bounded broker connect/publish timeouts (e.g. `socket_connect_timeout`, `socket_timeout` and/or transport options) so a dead broker cannot hang the redirect path; exact values recorded with Celery config in `3.1` and tested in `3.3`/`7.2`.
  - **Rate limits:** create limits exact from handoff (`RATE_LIMIT_CREATE_AUTH=60/min`, `RATE_LIMIT_CREATE_ANON=10/min` per IP); redirect limit configurable **`RATE_LIMIT_REDIRECT_PER_IP` default `6000/min`** (100 rps per IP), applied per client IP using the same Redis counter scheme (window 60 s). 429 responses include `Retry-After` and the standard error envelope (`rate_limited`).
  - **Load-test override:** the `7.5` load procedure raises `RATE_LIMIT_REDIRECT_PER_IP` to a documented high value for the load-generator identity via a temporary ConfigMap/env patch, records the override in evidence, and restores the default afterward. Defaults/thresholds in code are not weakened.
  - **Client IP trust:** uvicorn runs with proxy headers enabled (`--proxy-headers`) and `--forwarded-allow-ips` restricted to the ingress-nginx pod/namespace network (configured via env/config); only then is `X-Forwarded-For` client address used for rate limiting and `ip_hash`. Direct/local requests trust only explicit loopback configuration for tests. Spoof resistance verified in `7.4`.
- **Consequences:** Redis outage does not take down redirects; rate limits for redirect are operationally tunable; load test can exercise throughput without disabling code paths. Exact proxy-CIDR config is part of API deployment manifest (`5.7`).
- **Refs:** handoff §4 FR-2/FR-3/FR-8, §13, §19 R1/R4, §17 M6/M7.

---

## ADR-0012 — Toolchain, packaging and cross-platform command policy

- **Status:** Provisional
- **Context:** The host is Windows with WSL2 Ubuntu; Windows lacks Docker/make/kind/kubectl and has Python 3.15 only. Handoff requires Python 3.12, `pyproject.toml`, Makefile, pytest/ruff/mypy/pre-commit, GitHub Actions. Platform guardrail requires cross-platform (Windows/WSL2/Linux) commands and no `latest` tags.
- **Decision:**
  - Canonical local environment is **WSL2 Ubuntu-26.04** (ADR-0003); all plan verification commands are POSIX bash run from the repo root there. Windows users may run read-only/file commands from Git Bash where identical; PowerShell equivalents are noted only where OS-specific (`wsl.exe`, `%UserProfile%\.wslconfig`).
  - Python 3.12 is provisioned per-user with a **pinned `uv` release** inside WSL2; dependencies are declared in `pyproject.toml` with dependency groups (`core`, `dev`), locked in committed `uv.lock`, and installed with `uv sync --frozen`. `.python-version` pins `3.12`.
  - Dev dependencies add `pytest-cov` (coverage gate M1) and `pip-audit` (security gate M7) to the handoff list; versions pinned in `uv.lock`.
  - Docker base/runtime and all service images use explicit pinned tags or digests (e.g. `python:3.12-slim-bookworm@sha256:...`, `postgres:16.x`, `redis:7.x`, pinned MinIO release tag, `elasticsearch:8.x.y`, `kibana:8.x.y`, pinned ingress-nginx/kind/metrics-server/Fluent Bit). **No `:latest` tags** anywhere (manifests, compose, Dockerfile, CI, docs commands).
  - Step 1.5 pins the Python base digest `python:3.12-slim-bookworm@sha256:632b142d1919e68b62ff253ce73cec78dc0ea7ae7809f096f50e36311ac3d0b2`, the `uv` builder image `ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f`, and Debian bookworm `tini` `0.19.0-1+b3`. The actual runtime stage is a minimal `scratch` rootfs assembled from that same pinned Python base, `tini`, the locked core venv, and app code (ADR-0018) to satisfy the `<250 MB` and no-package-manager/no-shell constraints.
  - CI runs on `ubuntu-latest` with Python 3.12 via `uv`, matching local commands; Makefile targets are thin wrappers around the same commands.
- **Consequences:** First executable steps include toolchain provisioning (1.2) and metadata/lock creation (1.3). Exact patch versions are chosen at implementation and pinned in the relevant artifact; upgrades require a deliberate change.
- **Refs:** handoff §7, §17 M0/M7; observed host 2026-12-24.

---

## ADR-0013 — Link ownership and authorization rules

- **Status:** Provisional
- **Context:** Handoff §10 marks auth requirements per endpoint (`optional`, `required`) but does not state whether authenticated users can list/patch other users' links, or how anonymous links behave under PATCH.
- **Decision:**
  - `POST /api/v1/links`: optional auth; if authenticated, `owner_id = current_user.id`, else `NULL`.
  - `GET /api/v1/links`: requires auth; returns only links where `owner_id = current_user.id`, paginated (`limit` default 20, max 100; `offset` default 0), ordered by `created_at DESC`.
  - `GET /api/v1/links/{code}`: optional auth per contract; returns link metadata for any existing code.
  - `PATCH /api/v1/links/{code}`: requires auth **and ownership**; non-owner → 403, unknown → 404, anonymous link (`owner_id IS NULL`) → 403 (not editable). PATCH invalidates/refreshes `link:{code}` cache.
  - `GET /links/{code}/stats`, redirect, export endpoints: follow handoff auth column (optional auth) without extra ownership restrictions in v1.
- **Consequences:** Prevents horizontal privilege escalation on link mutation/listing while staying within the API contract. Any change to public/private access policy needs a new ADR.
- **Refs:** handoff §10, §4 FR-2/FR-5.

---

## ADR-0014 — Secrets management in v1

- **Status:** Provisional
- **Context:** Handoff requires no secret values in git; config via ConfigMap/Secret; `.env.example` documents names only; R9 covers JWT secret leakage. No secret manager is mandated for v1.
- **Decision:**
  - Committed Kubernetes Secret manifests contain **placeholders only** (`deploy/k8s/base/secret.example.yaml`); a dev-only generator script (`scripts/k8s-secrets-dev.sh` or equivalent in `5.2`) creates real local Secret values from `.env`/random generation. `.env` is gitignored; `.env.example` lists variable names with empty/placeholder values and comments only.
  - Required Secret keys: `DATABASE_URL`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, `JWT_SECRET`, `IP_HASH_SALT` (plus any credential material needed by backing services). ConfigMap keys: non-sensitive env from handoff §13 + `MINIO_PUBLIC_ENDPOINT`, `RATE_LIMIT_REDIRECT_PER_IP`.
  - Secrets are mounted as env vars only into workloads that require them (API/worker/migrate/beat as appropriate; backing services get their own bootstrap secrets). Logs/tests/evidence never print values; tests assert redaction.
  - External Secrets Operator/Vault integration is Stretch `ST.3`, not v1.
- **Consequences:** Local setup includes a documented Secret generation step; reviewers can run v1 without any external secret store. Production secret management requires a future ADR.
- **Refs:** handoff §13, §15, §19 R9.

---

## ADR-0015 — Privacy, hashing, time and logging redaction

- **Status:** Provisional
- **Context:** Handoff requires `ip_hash = sha256(ip + salt)` (salt not in env list), UTC everywhere (Q12), no raw IPs/tokens/passwords in logs, country nullable with GeoIP skipped (Q7), presigned URL redaction (R12).
- **Decision:**
  - Add `IP_HASH_SALT` to app Secrets; compute `ip_hash = hex(sha256(client_ip + IP_HASH_SALT))` in the API before enqueueing; raw client IP is never logged, stored, or passed to Celery. Salt rotation requires new ADR (changes uniqueness continuity).
  - All timestamps are timezone-aware UTC; rollup day = UTC date of `clicked_at`.
  - `country` is nullable/NULL in `click_events` and `'unknown'` in rollups when GeoIP is skipped.
  - Logging redaction denies passwords, JWTs/refresh tokens, `Authorization` headers, raw IPs, and presigned URL query strings (`X-Amz-*`/signature); only object key or task ID may be logged.
- **Consequences:** Unique visitors depend on salt stability; operational docs note salt must be preserved across deployments. GeoIP can be added later in worker only (never redirect path).
- **Refs:** handoff §4 FR-2/NFR-5/NFR-6, §12, §17 M2, §19 R10/R12.

---

## ADR-0016 — MinIO internal vs public endpoint for presigned URLs

- **Status:** Provisional
- **Context:** Handoff §13 defines only `MINIO_ENDPOINT=http://minio:9000`. boto3 presigned URLs embed the endpoint host used to sign; a pod-signed URL with host `minio:9000` is not resolvable by a host/browser client (especially in kind/compose). Handoff M4 acceptance requires downloading the CSV from the presigned URL.
- **Decision:**
  - Keep `MINIO_ENDPOINT` for server-side operations (put/get/head/bucket ensure). Add **`MINIO_PUBLIC_ENDPOINT`** (optional, defaults to `MINIO_ENDPOINT`) used by a separate presigning client (same credentials, path-style addressing, signature v4, default region) so generated URLs point to a client-reachable host.
  - Local dev: compose sets `MINIO_PUBLIC_ENDPOINT=http://localhost:9000` (MinIO port exposed on host). Kind: verification uses `kubectl -n hoprelay port-forward svc/minio 9000:9000` with `MINIO_PUBLIC_ENDPOINT=http://localhost:9000` in the ConfigMap; production would point to the public S3/S3-compatible endpoint.
  - Presigned URL TTL = 3600 s; bucket `reports` stays private; full URL never logged (redact query strings/signatures).
- **Consequences:** `.env.example`/ConfigMap gain one documented non-secret variable; presigned downloads are actually testable by a local client; no product behavior change.
- **Refs:** handoff §4 FR-7, §13, §17 M4, §19 R12.

---

## ADR-0017 — Product and identifier naming standardized on HopRelay

- **Status:** Accepted (owner correction, 2026-12-25)
- **Context:** The initial handoff v1.0 draft and the derived planning baseline used an erroneous product name and identifier prefix. The project and GitHub repository are **HopRelay** / `hoprelay` (`alireza15bagheri/hoprelay`); implementation had not started, so there is no compatibility constraint.
- **Decision:**
  - Product name is **HopRelay**; repository is `alireza15bagheri/hoprelay`; project root is the repository root (no nested wrapper directory; ADR-0002 unchanged).
  - All lowercase identifiers use `hoprelay`: PostgreSQL database `hoprelay`; Elasticsearch index/ILM/template `hoprelay-logs-*` / `hoprelay-logs-policy` / `hoprelay-logs-template`; kind cluster `hoprelay`; Kubernetes namespace `hoprelay`; Ingress host `hoprelay.local` (optional dev Kibana host `kibana.hoprelay.local`); resource names `hoprelay-*`; app image tags `hoprelay:local`, `hoprelay:<git-sha>`, `hoprelay:local-<n>`, `hoprelay:rollout-test`; stretch Helm chart path `deploy/helm/hoprelay/`.
  - The v1.0 handoff source document and every planning document were corrected in place. All future code, manifests, scripts, tests, CI, evidence, and commands must use `hoprelay`/`HopRelay` only.
- **Consequences:** Earlier drafts are superseded on naming; no alternate prefix or alias is retained. Verification may assert the erroneous name is absent from repository files and the handoff.
- **Refs:** owner correction 2026-12-25; handoff §1, §8, §12, §13, §14; ADR-0002.

---

## ADR-0018 — Minimal runtime image assembled from pinned Python base

- **Status:** Provisional
- **Context:** Step 1.5 requires a multi-stage image from `python:3.12-slim-bookworm@sha256:<pinned>` with `tini`, locked `uv.lock` dependencies in a venv, app code, non-root UID 10001, read-only-root-FS compatibility, and total size `<250 MB`; handoff NFR-8 adds no package manager and no shell (or minimal). The pinned `python:3.12-slim-bookworm` image is 185,296,688 bytes by itself (Docker `.Size`) and the locked core-only venv adds ~106 MB of files, so a direct `FROM python:3.12-slim-bookworm` runtime would exceed 250 MB and retain `apt`/`dpkg`/`pip`/shell. The single-node kind/WSL2 host is `x86_64`.
- **Decision:**
  - Keep the pinned Python image as the source of Python 3.12.16 runtime files and as the builder base; use `ghcr.io/astral-sh/uv:0.14.0@sha256:...` for `uv sync --frozen --no-dev --no-install-project` into `/opt/venv`.
  - The final `scratch` runtime stage copies only: minimal Python stdlib (pip/ensurepip/idle/tkinter/tests removed), `libpython3.12.so.1.0`, explicitly listed shared libraries required by Python/core extensions, `tini`, CA/OpenSSL config, zoneinfo, nsswitch/passwd/group, `/tmp` (1777), `/opt/venv`, and `app/`. It exposes no shell, `apt`/`dpkg`, `pip`, compiler/build trees, or package lists, sets `USER 10001:10001`, `ENTRYPOINT ["/usr/bin/tini","--"]`, and default API `CMD` with `--no-access-log`.
  - Runtime image is amd64/x86_64 only for now, matching the current WSL2/kind host; adding arm64 requires per-architecture shared-library lists.
- **Consequences:** Image `.Size` is 223,783,342 bytes (<250 MB), runs as UID 10001 under `tini`, returns `/healthz` `{"status":"ok"}` including with `--read-only --tmpfs /tmp`, and contains no shell/package manager. Future native dependencies must update the explicit shared-library list; multi-arch builds need a follow-up.
- **Refs:** handoff NFR-8, §7 container row; Step 1.5; ADR-0003, ADR-0012; `deploy/docker/Dockerfile`; `docs/evidence/1.5-image.md`.

---

## ADR-0019 — Local-dev object storage uses maintained MinIO-compatible Silo image

- **Status:** Provisional
- **Context:** Step 1.6 requires MinIO with a pinned image and a `minio-init` service creating the private `reports` bucket. On 2026-12-31 the upstream community image is no longer anonymously pullable: Docker Hub `minio/minio` returns repository not found/pull access denied, and Quay `quay.io/minio/minio` returns `401 Unauthorized` for anonymous pulls. MinIO's successor image `quay.io/minio/aistor/minio` is pullable (`RELEASE.2026-09-19T17-05-25Z` inspected) but requires a per-deployment license file and refuses S3 operations without one (`No license is installed`), which is incompatible with a zero-credential, reproducible local dev stack.
- **Decision:**
  - Use the pinned community fork image `pgsty/silo:RELEASE.2026-12-26T00-00-00Z` (digest `sha256:4689ceceda2aa0fd266c3c25036442a5c3af47abff78598a29c6df567c0942b8`, AGPLv3, maintained MinIO server fork) for the compose service named `minio`.
  - Silo preserves the S3 API, `MINIO_ROOT_USER`/`MINIO_ROOT_PASSWORD`, legacy `MINIO_*` environment variables, `x-minio-*` headers, and `/minio/*` health routes; the image bundles both `silo` and `mcli`.
  - `minio-init` uses the same pinned image and bundles `mcli` to idempotently create bucket `reports` and set anonymous access to `private`. Application contract variables remain `MINIO_ENDPOINT`, `MINIO_PUBLIC_ENDPOINT`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, and `MINIO_BUCKET` (no rename).
  - This applies to local compose dev infrastructure (and dev backing services unless superseded by another ADR); production/stretch choices are out of scope and require a new ADR. No `:latest` tags are introduced.
- **Consequences:** Handoff/README refer to "MinIO" as the S3-compatible contract; the deployed binary is the maintained Silo fork instead of archived upstream MinIO community builds, avoiding unpatched upstream CVEs. Upgrades require reading Silo release notes and updating the pinned tag deliberately. If the owner requires vendor MinIO/AIStor specifically, license acquisition/storage and image selection need a follow-up ADR.
- **Refs:** handoff §7 stack, §13 object storage env, §17 M0; Step 1.6; ADR-0012, ADR-0016; `deploy/compose/docker-compose.dev.yml`; `docs/evidence/1.6-compose.md`.
