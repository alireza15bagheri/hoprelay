# HopRelay — Operations Runbook (Starter)

**Status:** Starter structure created at planning baseline (2026-12-24). Sections marked `TODO(step X.Y)` are filled with verified commands/procedures when that step executes. Do not treat placeholders as operational instructions.

**Companions:** [`ARCHITECTURE.md`](ARCHITECTURE.md) · [`EXECUTION_PLAN.md`](EXECUTION_PLAN.md) · [`DECISIONS.md`](DECISIONS.md) · [`POSTMORTEMS/`](POSTMORTEMS/README.md)

---

## 1. Service catalog

| Service | Workload (kind) | Port/Protocol | State | Owner (placeholder) |
|---|---|---|---|---|
| API | `deploy/api` (2–10 pods via HPA) | HTTP :8000 behind Ingress `hoprelay.local` | stateless | platform team |
| Worker | `deploy/worker` (1–4 HPA CPU fallback; KEDA stretch) | no Service; consumes Redis queue | stateless | platform team |
| Beat | `deploy/beat` (**1 replica**, `Recreate`) | no Service; enqueues every 300 s | stateless | platform team |
| Migrate Job | `job/migrate` | one-shot `alembic upgrade head` | stateless | platform team |
| PostgreSQL | `sts/postgres` (dev only) | :5432 | stateful (system of record) | platform team |
| Redis | `sts/redis` (dev only) | :6379 (DB0 cache/state, DB1 broker, DB2 results, DB3 rate/revocation) | stateful/ephemeral | platform team |
| MinIO (compose: pinned Silo fork, ADR-0019) | `sts/minio` (dev only) | :9000 API, console :9001 (local) | stateful (exports) | platform team |
| Elasticsearch | `sts/elasticsearch` (dev only) | :9200 via port-forward | stateful log index | platform team |
| Kibana | `deploy/kibana` (dev only) | :5601 via port-forward | stateless UI | platform team |
| Fluent Bit | `ds/fluent-bit` | DaemonSet | stateless | platform team |
| Ingress | `deploy/ingress-nginx-controller` (ns `ingress-nginx`) | :80/:443 host-mapped | stateless controller | platform team |

---

## 2. Health, readiness & startup checks

| Endpoint | Purpose | Expected |
|---|---|---|
| `GET /healthz` | Liveness — process is up; **no dependency checks** | `200 {"status":"ok"}` |
| `GET /readyz` | Readiness — Postgres ping + Redis ping | `200 {"status":"ready"}`; `503` when either backing dependency is unreachable |
| `GET /startupz` | Startup — application initialized / migrations applied (Alembic version matches expected head) | `200 {"status":"ready"}`; `503` otherwise |
| `GET /docs`, `/openapi.json` | API contract | `200` |

**Local/kind verification** (`TODO(step 2.2)` / `TODO(step 5.7)` — real commands become authoritative after those steps):

```bash
# Compose stack
curl -fsS http://localhost:8000/healthz
curl -fsS http://localhost:8000/readyz
curl -fsS http://localhost:8000/startupz
# Kind ingress
curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz
```

**Failure meaning:** `/healthz` fail → process dead/hung (restart pod investigated via logs); `/readyz` fail → Postgres or Redis unreachable (check pods/services/NetworkPolicy/secrets); `/startupz` fail → migration Job not completed/current (run `scripts/k8s-migrate.sh`). `kubectl -n hoprelay get pods`, `kubectl -n hoprelay describe pod <pod>`, `kubectl -n hoprelay logs <pod>`.

---

## 3. Local development bring-up / tear-down

Local compose stack: `deploy/compose/docker-compose.dev.yml` (verified in step 1.6). Canonical runtime is WSL2 Ubuntu from the repo root. Local-dev only; never expose these ports publicly.

**Prerequisite `.env`:** copy `.env.example` → `.env` (gitignored) and fill local-only values; never commit `.env`. Replace every `change-me` placeholder and add `POSTGRES_PASSWORD` matching the password in `DATABASE_URL` (`POSTGRES_USER`/`POSTGRES_DB` default to `hoprelay`; these bootstrap values are read by Compose, not application settings). `.env` holds host-reachable `localhost` URLs; the compose file injects service-DNS URLs (`postgres`, `redis`, `minio`) into containers and sets `MINIO_PUBLIC_ENDPOINT=http://localhost:9000` for local presigning.

```bash
dc() { docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env "$@"; }

dc up -d --build --wait            # postgres, redis, minio, minio-init (one-shot), api
curl -fsS http://localhost:8000/healthz   # {"status":"ok"}
dc ps
# dependency checks
dc exec -T redis redis-cli ping                         # PONG
dc exec -T postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'  # accepting connections
dc exec -T api python -c "import boto3, os; s3=boto3.client('s3', endpoint_url=os.environ['MINIO_ENDPOINT'], aws_access_key_id=os.environ['MINIO_ACCESS_KEY'], aws_secret_access_key=os.environ['MINIO_SECRET_KEY']); s3.head_bucket(Bucket=os.environ['MINIO_BUCKET']); print('bucket-ok')"
dc down -v                         # stops/removes containers and local volumes (data reset)
```

**Services and ports (host-local):**

| Service | Image / build | Host ports | Notes |
|---|---|---|---|
| `api` | `hoprelay:local` built from `deploy/docker/Dockerfile` | 8000 | depends on backing services healthy and `minio-init` completed successfully; `/healthz` check |
| `postgres` | `postgres:16.16-bookworm` | 5432 | volume `postgres_data`; `pg_isready` healthcheck |
| `redis` | `redis:7.4.12-bookworm` | 6379 | `appendonly yes`, volume `redis_data`; DB0 cache/metadata, DB1 broker, DB2 results, DB3 rate-limit/revocation (ADR-0008) |
| `minio` | `pgsty/silo:RELEASE.2026-12-26T00-00-00Z` (MinIO-compatible fork, ADR-0019) | 9000 API, 9001 console | volume `minio_data`; `silo healthcheck ready`; bucket `reports` |
| `minio-init` | `pgsty/silo:RELEASE.2026-12-26T00-00-00Z` | none | one-shot; idempotently creates private `reports` bucket via bundled `mcli`; exits 0 |

Worker and Beat services are added in phases 3/4.

**Make targets (step 1.7; canonical WSL2 Ubuntu from repo root):**

```bash
make help          # list targets
make dev-up        # dc up -d --build --wait
make dev-down      # dc down -v --remove-orphans
make logs          # follow compose service logs (tail 100)
make lint          # uv run ruff check .
make format        # uv run ruff format .
make typecheck     # uv run mypy app
make test          # uv run pytest -q
make build         # docker build --pull -f deploy/docker/Dockerfile -t hoprelay:local .
make migrate       # uv run alembic upgrade head (functional after step 2.1)
```

`k8s-up`/`k8s-down` are explicit non-zero placeholders until Phase 5 (step 5.8). No target hides command errors.

**Windows alternatives / raw commands (from repo root):** PowerShell: `wsl.exe make dev-up` (runs the canonical WSL2 target). Git Bash: `make dev-up` if GNU Make is on `PATH`, otherwise `wsl.exe make dev-up`. If `make` is unavailable, run the equivalent commands directly:

```bash
docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env up -d --build --wait   # dev-up
docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env down -v --remove-orphans  # dev-down
docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env logs -f --tail=100      # logs
uv run ruff check .                   # lint
uv run ruff format .                  # format
uv run mypy app                       # typecheck
uv run pytest -q                      # test
uv run alembic upgrade head           # migrate (functional after step 2.1)
docker build --pull -f deploy/docker/Dockerfile -t hoprelay:local .   # build
```

**Port conflicts (5432/6379/9000/9001/8000):** stop the conflicting local service or adjust published ports consistently; never change container DNS names. If the stack state is corrupt, reset local volumes with `dc down -v` and bring it up again; never leave orphan containers.

---

## 4. Kubernetes (kind) deployment order

`TODO(step 5.8)` scripts finalized; `TODO(step 6.6)` logging order added. Order enforced by `scripts/dev-up.sh`:

1. `kind` cluster + `ingress-nginx` + `metrics-server` (`scripts/k8s-cluster-up.sh`)
2. `namespace hoprelay` + base ConfigMap/Secret (dev generator `scripts/k8s-secrets-dev.sh`)/ServiceAccounts/RBAC
3. backing services StatefulSets: Postgres, Redis, MinIO + `minio-init` Job
4. build app image `hoprelay:local` + `kind load docker-image`
5. **migrate Job** (`scripts/k8s-migrate.sh`; delete old Job → apply → wait complete)
6. API → worker/Beat Deployments → Ingress
7. Phase 6 additions: Elasticsearch/Kibana → Fluent Bit DaemonSet → `elastic-setup` Job (ILM/template/Kibana saved objects)

```bash
bash scripts/dev-up.sh
bash scripts/dev-down.sh        # removes namespace resources
# kind delete cluster --name hoprelay   # optional full cluster removal
```

**Verify after deploy:** `kubectl -n hoprelay get pods` all Running/Ready (Jobs Completed); `curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz`; smoke script (`scripts/smoke-kind.sh`, step 5.9).

---

## 5. Rollout, rollback & recovery

- **Rolling update:** API uses `maxUnavailable: 0`, `maxSurge: 1`, probes, `preStop` sleep 5 s, `terminationGracePeriodSeconds: 30`; `kubectl -n hoprelay rollout status deploy/api`; rollback `kubectl -n hoprelay rollout undo deploy/api` (also for worker/beat).
- **Image update:** `bash scripts/build-image.sh` (or custom pinned tag), `kind load docker-image <tag> --name hoprelay`, `kubectl -n hoprelay set image deploy/api api=<tag>`; never use `:latest`. `TODO(step 7.3)` zero-downtime proof.
- **Migrations:** forward-only by default via `scripts/k8s-migrate.sh` **before** API rollout. Schema rollback only with explicit plan/backup; `TODO(step 5.4/7.6)` detailed downgrade procedure and caveats.
- **Namespace recovery:** `scripts/dev-down.sh` then `scripts/dev-up.sh` recreates dev stack; PVC data is deleted by `dev-down` in dev only (warn operator).
- **Backup/restore (procedures to be verified in Phase 5/7 — currently placeholders):**
  - Postgres: `TODO(step 7.6)` `pg_dump` via `kubectl exec` + restore into fresh PVC; document RPO/RTO for dev.
  - MinIO `reports`: exports regenerable from rollups; optional `mc mirror`/snapshot procedure.
  - Elasticsearch: logs rebuildable from stdout only while containers retained; snapshot repository procedure if needed (dev-only).
  - Redis: not a durable system of record; AOF only for dev convenience; losing Redis logs out sessions/loses queued clicks (accepted risk R1).
- **Secret rotation:** `TODO(step 5.2/7.6)` `JWT_SECRET` rotation invalidates all access/refresh tokens (users re-login); `IP_HASH_SALT` rotation changes uniqueness continuity (requires ADR); DB/MinIO credential rotation updates Secret + rolls workloads; never commit values.

---

## 6. Scaling & capacity

- **API:** HPA `api-hpa` 2–10 replicas on 70% CPU; PDB `minAvailable: 1`; single-node kind limits real spreading (`topologySpreadConstraints` uses `ScheduleAnyway`).
- **Worker:** HPA CPU fallback 1–4 (`worker-hpa`); KEDA queue-depth autoscaling is stretch `ST.1`; manual `kubectl -n hoprelay scale deploy/worker --replicas=3` documented/verified in `7.3`.
- **Beat:** **never > 1 replica**; deployment uses `strategy: Recreate`; rollup advisory lock is defense-in-depth. Do not scale Beat.
- **Host capacity (ADR-0003):** 7.8 GiB RAM host → run compose dev stack *or* kind stack, not simultaneously; ES heap 512 MB; watch `kubectl top nodes/pods`; WSL2 `.wslconfig` memory tuning recorded in evidence 1.2.

---

## 7. Observability operations (dev stack from Phase 6)

- **Access:** `kubectl -n hoprelay port-forward --address 127.0.0.1 svc/kibana 15601:5601` (Kibana UI `http://127.0.0.1:15601`) and `svc/elasticsearch 19200:9200`; ES/Kibana are **dev-only** (security disabled, cluster-internal, never expose publicly).
- **Index/ILM:** indices `hoprelay-logs-YYYY.MM.DD`; policy hot 7d → warm 30d → delete 90d; template `hoprelay-logs-template`; fields per `ARCHITECTURE.md` §8.
- **Kibana saved searches (created in 6.4):** `request_id` trace, error rate, redirect latency, worker task failures. `TODO(step 6.4)` paste real ES/Kibana queries here (KQL and `_search` JSON) for: full click lifecycle by `request_id`, errors last 15m, redirect latency percentiles, worker failures.
- **No app → ES dependency:** ES outage must not degrade serving; verified `6.5` / `7.2`; Fluent Bit buffers/retries and logs delivery errors in its own stdout.
- **Redaction:** never log tokens/passwords/raw IPs/presigned URLs; Fluent Bit drops `kubernetes.pod_ip`; uvicorn default access log disabled.

`TODO(step 6.3/6.4/6.5)` add real Fluent Bit/ES troubleshooting commands when implemented (e.g., check `kubectl -n hoprelay logs ds/fluent-bit`, index existence via `_cat/indices/hoprelay-logs-*`).

---

## 8. Failure playbooks (diagnostics filled in step 7.2)

| Symptom | First checks | Expected behavior / recovery |
|---|---|---|
| Redirect 5xx/500 | API logs by `request_id`, Redis/Postgres pods, `/readyz`, NetworkPolicies | No sync DB write; cache/rate limit fail-open; fix dependency |
| Redis down | `kubectl -n hoprelay logs sts/redis` / `dc logs redis`; API warning logs; `/readyz` 503 | Redirect falls back to Postgres miss path (302 preserved), enqueue error logged with `request_id`/`short_code`; restore Redis → readiness recovers; queued clicks during outage are lost (R1) |
| Postgres down | `/readyz` 503, API logs, Postgres pod logs/PVC | Readiness fails, pod removed from Service endpoints; `/healthz` stays 200; restore Postgres → ready |
| Enqueue failures / broker down | API error logs `enqueue_failed`-style with `request_id`, Celery inspect ping, Redis DB1 | Redirect still 302; worker processes backlog after recovery; no retry loop hanging requests (timeouts) |
| Worker backlog | Redis list length (`LLEN celery`), `kubectl top pods`, worker logs | Scale workers or fix slow task/DB; Beat continues scheduling safely via lock |
| Rollup skipped/locked | Worker logs advisory lock skip; `rollup_state.last_run_at`; Beat logs | Skip is expected under concurrency; next tick processes unrolled events; duplicates prevented |
| Export failed | `GET /api/v1/exports/{task_id}`, worker logs by `task_id`/`request_id`, MinIO health/creds/bucket, `MINIO_PUBLIC_ENDPOINT` | Retry export; object key `exports/{code}/{task_id}.csv`; presigned URL never logged |
| HTTP 429 | `Retry-After`, rate-limit config (`RATE_LIMIT_CREATE_*`, `RATE_LIMIT_REDIRECT_PER_IP`) | Expected limiting; tune config only deliberately; load-test override procedure in 7.5 must be restored |
| Logs missing in Kibana | Fluent Bit logs, ES health/pod, index `_cat/indices/hoprelay-logs-*`, NetworkPolicy | Serving unaffected; restore ES/Fluent Bit; logs remain on stdout/container runtime subject to rotation |
| Pod crashloop / startup fail | `kubectl describe pod`, logs, `/startupz` vs migration Job, Secret/ConfigMap keys | Run migration Job before rollout; fix config/creds; rollback to last good revision |
| Ingress 502/503 | ingress controller logs, Service endpoints, readiness, NetworkPolicy labels | Check readiness removal/preStop timing; rerun `smoke-kind.sh` |
| Load test latency breach | k6 summary, `kubectl top`, API/Redis latency, enqueue timeouts | Optimize hot path; never lower NFR-3 thresholds; record blocker if host-bound |

`TODO(step 7.2)` paste exact verified commands/output excerpts from `scripts/failure-drills.sh` here.

---

## 9. Security operations

- Containers: non-root UID 10001, read-only root FS, `/tmp` `emptyDir`, dropped capabilities; verify with `scripts/security-audit.sh` (`TODO(step 7.4)`).
- NetworkPolicies: only sanctioned paths (ARCHITECTURE §4); test unexpected egress/ingress denial via audit script.
- Secrets: dev Secret generated locally only; never commit `.env` or real values; committed `secret.example.yaml` contains `REPLACE_ME` placeholders.
- Dependencies: `uv run pip-audit` must be clean in CI; image size < 250 MB; keep pins current deliberately.
- Kibana/ES: dev-only, ClusterIP + port-forward; never publish ingress for the dev stack without ADR/security design (stretch ST.6 for production).

---

## 10. Incident management & postmortems

- Trigger a postmortem for: Sev-1/Sev-2 incidents, any data loss/corruption, customer-visible outage, failed chaos/failure drill, security incident/secret leak. Use [`docs/POSTMORTEMS/0000-template.md`](POSTMORTEMS/0000-template.md), index in [`docs/POSTMORTEMS/README.md`](POSTMORTEMS/README.md).
- Define **MTTR = time from detection to service mitigation/recovery** (record detection, mitigation, resolution timestamps in UTC; also note MTTD). Blameless review; action items must map to plan steps or new ADR-backed steps.
- Evidence links should include `request_id`s, Kibana queries/searches, relevant logs, and incident timeline.

---

## 11. Maintenance & retention

- Click events retention: keep 90 days (Q6); cleanup/partition job is deferred to v2 — `TODO(step 7.6)` document manual cleanup query if retention exceeded in long-running dev clusters.
- Rollups retained indefinitely (Q6).
- ES ILM hot 7d → warm 30d → delete 90d (verify via `_ilm/explain`).
- `visibility_timeout=3600` (Redis broker): tasks exceeding 1 h risk redelivery; all current tasks are short/idempotent — documented in README known limitations (`TODO(step 7.6)`).
- Periodic checks: `pip-audit`, image size, pin drift, evidence index completeness.
