# HopRelay — Execution Plan

**Status:** Planning baseline (2026-12-24); steps 1.1–1.7 complete (1.1–1.2 on 2026-12-25; 1.3 on 2026-12-26; 1.4 on 2026-12-27; 1.5 on 2026-12-29; 1.6 on 2026-12-31; 1.7 on 2027-01-01; 1.1 PASS WITH RISKS); remaining steps unchecked.
**Companions:** [`ROADMAP.md`](../ROADMAP.md) · [`DECISIONS.md`](DECISIONS.md) · [`ARCHITECTURE.md`](ARCHITECTURE.md) · [`AGENTS.md`](../AGENTS.md) · [`evidence/`](evidence/README.md)

This is the dependency-ordered work queue. Each step is self-contained and can be executed standalone by the daily prompt **`Execute step <STEP_ID> from docs/EXECUTION_PLAN.md`** (e.g., `Execute step 1.1 from docs/EXECUTION_PLAN.md`).

---

## How to execute a step

1. Read this file's step section completely, plus the ADRs it references and the relevant handoff section.
2. Verify every prerequisite (earlier step checked `[x]`, required services running). If a prerequisite is missing, stop and report — do not skip ahead.
3. Produce only the listed primary artifacts (plus follow-up doc updates). Do not implement later steps.
4. Run the **exact verification commands** from the repo root. All must exit 0 (commands assume `set -euo pipefail`).
5. If verification fails: do not mark the step complete; apply the failure/rollback check; record the blocker in the evidence file and stop.
6. Update the doc targets, write the evidence file where required, and change `[ ]` → `[x]` in this file **only after** verification passes.

### Conventions

- **Runtime:** WSL2 Ubuntu-26.04 (canonical, ADR-0003/0012) from repo root, bash. Windows PowerShell is used only for WSL host commands (`wsl.exe`, `%UserProfile%\.wslconfig`). Export `PYTHONUTF8=1`.
- **Compose helper** used in commands below (define once per shell):
  ```bash
  dc() { docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env "$@"; }
  ```
- **Environment file:** `.env` is local-only and gitignored; created from `.env.example` (names only) in step `1.3`/`1.6`. It holds **host-reachable** URLs (`localhost`) for host-run `make migrate`, tests, and scripts; the compose file injects service-DNS URLs (`postgres`, `redis`, `minio`) into containers explicitly. Never commit `.env` or real secrets.
- **Python:** all host commands run via `uv run ...` (Python 3.12 from `.python-version`, synced from `uv.lock`).
- **No `:latest`:** every image reference is a pinned version tag or digest; local app image is `hoprelay:local` (non-`latest`; rebuilt/loaded by `scripts/build-image.sh`).
- **Evidence:** gate/verification steps write `docs/evidence/<step-id>-<slug>.md` (screenshots/JSON allowed alongside). Record UTC timestamp, commit SHA, exact commands, summarized output, and pass/fail lines. Never paste secrets, tokens, or raw client IPs.
- **Step completion:** artifacts exist + verification commands exit 0 + evidence file exists (where specified) + doc updates applied + checkbox `[x]`.

### Pinned baseline (families fixed by handoff/ADRs; exact patch pins chosen in the introducing step)

| Component | Baseline |
|---|---|
| Python / tooling | Python 3.12 via `uv` (pinned `uv` release, committed `uv.lock`, `.python-version=3.12`); FastAPI/SQLAlchemy/Alembic/Pydantic v2/Celery 5/boto3/etc. exact pins in lock |
| Images | `python:3.12-slim-bookworm@sha256:...` runtime; PostgreSQL 16.x; Redis 7.x; MinIO pinned release tag; Elasticsearch/Kibana 8.x.x; Fluent Bit pinned tag; ingress-nginx/kind/metrics-server pinned releases; k6 pinned; no `:latest` |
| Cluster (local) | kind `hoprelay`, single node, host 80/443 mapped (single-node kind is expected; sample workloads use `ScheduleAnyway` topology spread) |
| Ports (dev) | API `http://localhost:8000` (compose) / `http://hoprelay.local` (kind via ingress); Postgres 5432; Redis 6379; MinIO 9000 (API) + 9001 (console); ES 9200/Kibana 5601 only via port-forward in kind |

---

## Phase 1 — Foundation & Local Development Stack (handoff M0)

### [x] 1.1 Workstation preflight & capacity baseline

- **Goal:** Confirm the canonical host meets the baseline and record environment gaps/risks before installing anything.
- **Prerequisites:** Repository cloned; shell access (no installed tooling required).
- **Primary artifacts:** `scripts/preflight.sh` (POSIX bash: checks Linux/WSL2, ≥ 7.5 GiB RAM visible, ≥ 4 logical CPUs, ≥ 40 GB free on repo volume; prints installed/missing tools; exits non-zero only on capacity/OS failure); `docs/evidence/1.1-preflight.md` (OS, WSL distro, RAM/CPU/disk, tool status incl. missing `docker`/`make`/`kind`/`kubectl`/`k6`/`python3.12`, capacity decision line `Decision: PASS | PASS WITH RISKS | FAIL`, chosen WSL2 `.wslconfig` recommendation).
- **Verification:**
  ```bash
  bash scripts/preflight.sh
  test -s docs/evidence/1.1-preflight.md
  grep -Eq '^Decision: (PASS|PASS WITH RISKS)$' docs/evidence/1.1-preflight.md
  grep -q '^Runtime: WSL2 ' docs/evidence/1.1-preflight.md
  ```
- **Failure / rollback check:** If OS is not Linux/WSL2 or capacity below baseline → record `Decision: FAIL`, stop and raise blocker (no repo rollback needed). Observed host at planning time (7.8 GiB RAM, 12 logical CPUs, 60 GB free, WSL2 Ubuntu-26.04) is expected to pass as `PASS WITH RISKS` under ADR-0003.
- **Doc updates:** `docs/evidence/1.1-preflight.md`, [`DECISIONS.md`](DECISIONS.md) ADR-0003 (note actual observed values if different).

### [x] 1.2 Provision WSL2 toolchain (Docker Engine/Compose, uv + Python 3.12, make, git)

- **Goal:** Make the canonical WSL2 Ubuntu distro capable of building images, running compose, and executing Python 3.12 project tasks using pinned tools. Record chosen tool versions (no `latest` installers).
- **Prerequisites:** `1.1` complete with PASS / PASS WITH RISKS.
- **Primary artifacts:** `docs/evidence/1.2-toolchain.md` (pinned `uv` version, Docker Engine/Compose versions, Python 3.12 patch, make/git versions, WSL memory config actually applied or recommended). Optional host config advice recorded there: `%UserProfile%\.wslconfig` with `memory=6GB`, `processors=8`, `swap=4GB` for this 8 GB host (user applies on Windows; not auto-edited).
- **Verification:**
  ```bash
  docker version --format '{{.Server.Version}}'
  docker compose version
  uv --version
  uv python find 3.12
  make --version | head -n 1
  git --version
  test -s docs/evidence/1.2-toolchain.md
  ```
- **Failure / rollback check:** If Docker daemon cannot run inside WSL2 (virtualization/Docker Desktop integration disabled), stop and record blocker; do not proceed to 1.3+. Rollback = uninstall added packages if user requests; no repo changes.
- **Doc updates:** `docs/evidence/1.2-toolchain.md`, ADR-0012 version note if different from baseline.

### [x] 1.3 Repository scaffold & Python project metadata

- **Goal:** Create reproducible project metadata, dependency lockfile, quality tooling configs, and env template (names only) without application logic.
- **Prerequisites:** `1.2` complete.
- **Primary artifacts:** `pyproject.toml` (project metadata, Python `>=3.12,<3.13`, dependency groups `core` + `dev` per handoff §7 plus `pytest-cov`, `pip-audit`; ruff/mypy/pytest config), `uv.lock`, `.python-version` (`3.12`), `.gitignore` (`.env`, `.venv`, caches, `deploy/k8s/.image-tag`, evidence temp files), `.editorconfig`, `.dockerignore`, `.env.example` (all handoff §13 variable names + `IP_HASH_SALT`, `MINIO_PUBLIC_ENDPOINT`, `RATE_LIMIT_REDIRECT_PER_IP`, optional `REDIS_STATE_URL`, plus test-only `TEST_DATABASE_URL`, `TEST_REDIS_URL`; placeholder values/comments only), `.pre-commit-config.yaml` (pinned hook revs: ruff, ruff-format, mypy or local hooks, trailing-whitespace/end-of-file/yaml checks), `app/__init__.py`, `tests/__init__.py`.
- **Verification:**
  ```bash
  test "$(cat .python-version)" = "3.12"
  uv lock --check
  uv sync --frozen
  uv run python -c "import sys; assert sys.version_info[:2] == (3, 12), sys.version"
  uv run ruff check .
  uv run ruff format --check .
  uv run mypy app
  uv run pre-commit run --files pyproject.toml .pre-commit-config.yaml .env.example .gitignore .editorconfig .dockerignore app/__init__.py tests/__init__.py
  git check-ignore -q .env
  grep -q '^IP_HASH_SALT=' .env.example && grep -q '^MINIO_PUBLIC_ENDPOINT=' .env.example && grep -q '^RATE_LIMIT_REDIRECT_PER_IP=' .env.example
  ```
- **Failure / rollback check:** If lock resolution conflicts, adjust constraints deliberately, regenerate `uv.lock`, re-run; never remove the lockfile or commit `.env`. If hooks modify files, re-run verification after committing the formatted result. Rollback: delete added scaffold files.
- **Doc updates:** `CHANGELOG.md` `[Unreleased]` (project scaffold), `docs/evidence/1.3-scaffold.md` (command summary + version pins).

### [x] 1.4 FastAPI skeleton, settings & health endpoint

- **Goal:** Bootable FastAPI app factory with pydantic-settings config, minimal `/` HTML landing page linking to `/docs`, and liveness `/healthz`; tests first baseline.
- **Prerequisites:** `1.3` complete.
- **Primary artifacts:** `app/main.py` (`create_app()` factory, lifespan placeholder, `/` HTML, `/healthz` → `{"status":"ok"}`), `app/config.py` (pydantic-settings `Settings` reading env/`.env`; all names from `.env.example`, sane local defaults only for non-secrets), `tests/conftest.py` (TestClient fixture), `tests/test_health.py` (health returns 200 + body; `/` 200 text/html with `/docs` link).
- **Verification:**
  ```bash
  uv run pytest -q tests/test_health.py
  uv run python -c "from app.main import create_app; app=create_app(); paths={r.path for r in app.routes}; assert {'/', '/healthz', '/docs', '/openapi.json'} <= paths, paths"
  uv run ruff check app tests && uv run mypy app
  ```
- **Failure / rollback check:** If settings validation fails on missing `.env`, ensure non-secret defaults/computed host dev URLs do not require secrets to import; never hardcode real secrets. Rollback: revert `app/main.py`, `app/config.py`, tests.
- **Doc updates:** `CHANGELOG.md` `[Unreleased]`, `docs/evidence/1.4-api-skeleton.md`.

### [x] 1.5 Multi-stage non-root container image

- **Goal:** Single production-style image for API/worker/Beat: multi-stage build, `tini` as PID 1 entrypoint, non-root UID 10001, read-only-root-FS compatible, no build tools/package lists in runtime, image < 250 MB, `CMD` runs API.
- **Prerequisites:** `1.3`, `1.4` complete.
- **Primary artifacts:** `deploy/docker/Dockerfile` (builder stage installs dependencies from `uv.lock` into venv; runtime `python:3.12-slim-bookworm@sha256:<pinned>` with `tini`, venv + app code, `USER 10001:10001`, `ENTRYPOINT ["/usr/bin/tini","--"]`, default `CMD ["uvicorn","app.main:app","--host","0.0.0.0","--port","8000","--no-access-log"]` where `--no-access-log` prevents raw client IP leakage — structured middleware logs access instead; kind Deployment overrides `args` in `5.7` with `--proxy-headers --forwarded-allow-ips=<ingress CIDR>`), `.dockerignore` final rule.
- **Verification:**
  ```bash
  docker build --pull -f deploy/docker/Dockerfile -t hoprelay:local .
  size=$(docker image inspect hoprelay:local --format '{{.Size}}'); test "$size" -lt 250000000; echo "image bytes=$size"
  test "$(docker run --rm --entrypoint id hoprelay:local -u)" != "0"
  docker run -d --rm --name hoprelay-smoke -p 18080:8000 hoprelay:local
  trap 'docker rm -f hoprelay-smoke >/dev/null 2>&1 || true' EXIT
  for i in $(seq 1 20); do curl -fsS http://127.0.0.1:18080/healthz && break; sleep 1; done
  curl -fsS http://127.0.0.1:18080/healthz | grep -q '"status":"ok"'
  docker rm -f hoprelay-smoke
  ```
- **Failure / rollback check:** Image too large → inspect layers (`docker history hoprelay:local`), strip build artifacts; non-root failure → fix `USER`; container fails under read-only FS → ensure nothing writes outside `/tmp`. Rollback: delete Dockerfile; no runtime state.
- **Doc updates:** `docs/evidence/1.5-image.md` (size, uid, health output), ADR-0012 note pinned base digest.

### [x] 1.6 Local compose dev stack (Postgres, Redis, MinIO, bucket init, API)

- **Goal:** Reproducible local stack: Postgres 16, Redis 7 (`appendonly yes`, Redis DB layout per ADR-0008), MinIO + `minio-init` creating private `reports` bucket, API service built from `deploy/docker/Dockerfile`; healthchecks, named volumes, explicit pinned tags, container env URLs (service DNS) while `.env` provides host-local values.
- **Prerequisites:** `1.5` complete.
- **Primary artifacts:** `.env` (gitignored local copy created from `.env.example` with local-only dev values incl. host `localhost` URLs), `deploy/compose/docker-compose.dev.yml` (services `postgres`, `redis`, `minio`, `minio-init`, `api`; network; volumes; `api` `ports: 8000:8000`, depends_on healthy; `MINIO_PUBLIC_ENDPOINT=http://localhost:9000` for local presigning; `docker compose config`-valid; no `:latest`).
- **Verification:**
  ```bash
  test -f .env && git check-ignore -q .env
  docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env config --quiet
  ! grep -nE 'image:.*:latest' deploy/compose/docker-compose.dev.yml
  make dev-up
  curl -fsS http://localhost:8000/healthz | grep -q '"status":"ok"'
  dc exec -T redis redis-cli ping | grep -qx PONG
  dc exec -T postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"' | grep -q accepting
  dc exec -T api python -c "import boto3, os; s3=boto3.client('s3', endpoint_url=os.environ['MINIO_ENDPOINT'], aws_access_key_id=os.environ['MINIO_ACCESS_KEY'], aws_secret_access_key=os.environ['MINIO_SECRET_KEY']); s3.head_bucket(Bucket=os.environ['MINIO_BUCKET']); print('bucket-ok')" | grep -q bucket-ok
  ```
- **Failure / rollback check:** If `make dev-up` is not yet defined (introduced in 1.7), run `dc up -d --build --wait` for this step, then `dc down -v`; never leave orphan containers. Port conflicts (5432/6379/9000/8000) → stop conflicting local services or change published ports consistently (document in evidence). Volume corruption → `dc down -v` reset (local dev only).
- **Doc updates:** `docs/evidence/1.6-compose.md`, `docs/RUNBOOK.md` §Local bring-up (replace placeholder with actual service list/ports).

### [x] 1.7 Developer task runner (Makefile) & local scripts

- **Goal:** One-command local workflows wrapping verified commands; cross-platform notes (WSL2/Make canonical; raw commands for Git Bash/PowerShell).
- **Prerequisites:** `1.6` complete.
- **Primary artifacts:** `Makefile` with targets: `help` (default), `dev-up` (`dc up -d --build --wait`), `dev-down` (`dc down -v --remove-orphans`), `logs`, `migrate` (`uv run alembic upgrade head`; functional after 2.1), `lint` (`uv run ruff check .`), `format`, `typecheck` (`uv run mypy app`), `test` (`uv run pytest -q`), `build` (`docker build --pull -f deploy/docker/Dockerfile -t hoprelay:local .`), `k8s-up`/`k8s-down` placeholders documented for Phase 5; `.PHONY` declared. `scripts/` directory ready for later scripts.
- **Verification:**
  ```bash
  make help | grep -Eq 'dev-up|dev-down|lint|test|migrate|build'
  make dev-down
  make dev-up
  curl -fsS http://localhost:8000/healthz | grep -q '"status":"ok"'
  make lint typecheck test
  make dev-down
  ```
- **Failure / rollback check:** Targets must never hide errors (`set -euo pipefail` for scripts; Make fails on non-zero). If `make` is unavailable, stop (canonical env requires it from 1.2); document direct commands. Rollback: revert Makefile.
- **Doc updates:** `docs/evidence/1.7-devtools.md`, README quickstart placeholder updated if command names differ.

### [ ] 1.8 CI baseline (GitHub Actions: lint, type-check, tests, image build)

- **Goal:** Pull-request and push CI in GitHub Actions (ubuntu-latest, Python 3.12 via pinned `uv`, Docker build) with no registry push and no secrets required; reproducible locally via `make` targets.
- **Prerequisites:** `1.7` complete; repository on GitHub reachable via SSH (push already verified).
- **Primary artifacts:** `.github/workflows/ci.yml` (triggers `pull_request` + `push` to `main`; jobs: `lint` ruff check/format, `typecheck` mypy, `test` pytest, `build` docker build; pinned action versions e.g. `actions/checkout@v4`-style explicit tags, pinned `uv` version; `concurrency` cancel-in-progress; no registry login/push).
- **Verification:**
  ```bash
  test -f .github/workflows/ci.yml
  grep -q 'ruff check' .github/workflows/ci.yml && grep -q 'mypy' .github/workflows/ci.yml && grep -q 'pytest' .github/workflows/ci.yml && grep -q 'docker build' .github/workflows/ci.yml
  ! grep -n 'pull_request_target' .github/workflows/ci.yml
  make lint typecheck test build
  git status --short .github/workflows/ci.yml
  ```
  After pushing the branch/commit (user-authorized), record the green workflow run URL in `docs/evidence/1.8-ci.md`.
- **Failure / rollback check:** If GitHub-hosted run fails while local passes, inspect job logs and fix workflow; don't bypass with `continue-on-error`. Rollback: delete workflow file (no runtime impact).
- **Doc updates:** `docs/evidence/1.8-ci.md`, `CHANGELOG.md`.

### [ ] 1.9 Phase 1 gate & evidence

- **Goal:** Demonstrate M0 acceptance on a clean state and capture gate evidence.
- **Prerequisites:** `1.1`–`1.8` complete.
- **Primary artifacts:** `docs/evidence/1.9-phase-1-gate.md` (commit SHA, commands/outputs, CI run link, acceptance checklist M0), updated checkboxes here.
- **Verification:**
  ```bash
  make dev-down
  make dev-up
  curl -fsS http://localhost:8000/healthz | grep -q '"status":"ok"'
  make lint typecheck test
  make build
  test -s docs/evidence/1.9-phase-1-gate.md
  grep -q '"status":"ok"' docs/evidence/1.9-phase-1-gate.md
  make dev-down
  ```
- **Failure / rollback check:** Any failing check blocks Phase 2; fix root cause (never weaken CI/tests); rerun from `make dev-down`. If Docker/host capacity is exhausted, follow ADR-0003 mitigations and record risk.
- **Doc updates:** `docs/evidence/1.9-phase-1-gate.md`, `CHANGELOG.md` `[Unreleased]`, this file (`1.1`–`1.9` → `[x]`).

---

## Phase 2 — Core API, Auth, Links & Redirect (handoff M1)

### [ ] 2.1 Data model & initial Alembic migration

- **Goal:** Implement handoff §8.1 schema plus ADR-0010 additive rollup-dimension tables as SQLAlchemy 2.x models and Alembic initial migration (with `citext` extension); ensure downgrade/upgrade both work.
- **Prerequisites:** `1.9` complete.
- **Primary artifacts:** `app/db.py` (engine/session factory from `DATABASE_URL`), `app/models/__init__.py`, `app/models/user.py`, `app/models/link.py`, `app/models/click.py` (`users`, `short_urls`, `click_events`, `click_daily_rollup`, `click_referrer_daily_rollup`, `click_country_daily_rollup`, `rollup_state`; all handoff columns/indexes/constraints/defaults, UUID PKs `gen_random_uuid()`, CITEXT email, UTC timestamptz, `click_count_cached`, `rolled_up_at` partial index), `alembic.ini`, `migrations/env.py`, `migrations/script.py.mako`, `migrations/versions/0001_initial_schema.py`, `tests/test_models.py` (metadata vs migration table parity; citext/extension; constraints).
- **Verification:**
  ```bash
  make dev-down && make dev-up
  make migrate
  dc exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\dt"' | grep -Eq 'click_daily_rollup'
  dc exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\dt"' | grep -Eq 'click_referrer_daily_rollup'
  dc exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\d short_urls"' | grep -Eq 'short_code'
  uv run alembic downgrade base
  uv run alembic upgrade head
  uv run alembic current | grep -q '0001'
  uv run pytest -q tests/test_models.py
  ```
- **Failure / rollback check:** Migration failure → run `uv run alembic downgrade base`; fix migration (never edit an applied shared migration without resetting local volume in dev); `make dev-down` resets volumes. If model/migration drift detected by tests, fix models/migration before continuing.
- **Doc updates:** `docs/ARCHITECTURE.md` §3 data dictionary note if schema details differ; `docs/evidence/2.1-migrations.md`; `CHANGELOG.md`.

### [ ] 2.2 Platform plumbing: Redis, JSON logging, request-id middleware, error envelope, `/readyz` & `/startupz`

- **Goal:** Cross-cutting runtime foundation: Redis clients per ADR-0008, JSON logging with contextvars + X-Request-ID middleware, unified error envelope, readiness/startup probes. No secrets/raw IPs in logs; uvicorn default access log disabled (compose command `--no-access-log`) and replaced by structured request log without client IP.
- **Prerequisites:** `2.1` complete.
- **Primary artifacts:** `app/redis_client.py` (cache DB0 + state DB3 + Celery URL config; ping helper), `app/logging_config.py` (python-json-logger JSON formatter; mandatory fields `timestamp, level, service, logger, message, request_id`; contextvars for `request_id`/`short_code`/`task_id`; redaction filter; `service` from env `SERVICE_NAME` default `api`), `app/main.py` updated (middleware validates inbound `X-Request-ID` against `^[A-Za-z0-9._-]{8,64}$` else generates UUID; sets contextvar, response header `X-Request-ID`; structured access log without IP/query secrets; exception handlers producing `{"error":{"code","message","request_id"}}` for HTTP/validation/500), `app/api/health.py` (`/healthz` process-only; `/readyz` Postgres `SELECT 1` + Redis ping → 200/503; `/startupz` checks Alembic `alembic_version` matches expected head → 200/503), `tests/test_logging.py`, `tests/test_health.py` updated, `tests/test_errors.py`, `.env.example` includes `SERVICE_NAME`.
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_health.py tests/test_logging.py tests/test_errors.py
  curl -fsS http://localhost:8000/readyz | grep -q '"status":"ready"'
  curl -fsS http://localhost:8000/startupz | grep -q '"status":"ready"'
  rid=$(curl -s -D - -o /dev/null http://localhost:8000/healthz | tr -d '\r' | awk -F': ' 'tolower($1)=="x-request-id"{print $2}'); test -n "$rid"
  dc stop redis
  test "$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8000/readyz)" = "503"
  curl -fsS http://localhost:8000/healthz | grep -q '"status":"ok"'
  dc start redis
  for i in $(seq 1 15); do curl -fsS http://localhost:8000/readyz >/dev/null && break; sleep 1; done
  ```
- **Failure / rollback check:** If `/readyz` doesn't flip to 503 with Redis stopped, fix dependency check; tests must assert JSON log line fields and malformed request-id regeneration. Rollback: revert these files; DB schema unaffected.
- **Doc updates:** `docs/ARCHITECTURE.md` §8 if field names added; `docs/RUNBOOK.md` §Health checks (replace placeholder with actual endpoints); `docs/evidence/2.2-platform.md`; `CHANGELOG.md`.

### [ ] 2.3 Auth lifecycle (register/login/refresh/logout)

- **Goal:** FR-1 complete: register (email/password min 12, bcrypt), login (15 min JWT HS256 with `jti`, 7-day refresh token stored in Redis `refresh:{user_id}:{token_id}`), refresh rotation invalidating old token, logout deleting refresh token and adding `revoked:{jti}` in Redis DB3 until access expiry.
- **Prerequisites:** `2.2` complete.
- **Primary artifacts:** `app/schemas/auth.py`, `app/services/auth_service.py`, `app/api/auth.py` (`POST /api/v1/auth/register|login|refresh|logout`), `app/api/deps.py` (Bearer parsing, current-user + optional-user dependencies, revocation check), `tests/test_auth.py` (register 201 duplicate 409/validation 422; login 200; wrong password 401; refresh rotates and old refresh rejected; reuse detection; logout 204 revokes access + refresh; expired/invalid token 401; no token logging).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_auth.py
  uv run ruff check app tests && uv run mypy app
  ```
- **Failure / rollback check:** If refresh replay succeeds or access token works after logout → fix Redis keys/revocation check; tests must fail before fix. Do not store refresh tokens in Postgres or process memory. Rollback: revert auth files; migration unchanged (users table remains).
- **Doc updates:** `docs/evidence/2.3-auth.md`, `CHANGELOG.md`.

### [ ] 2.4 Link creation & metadata endpoints (base62, validation, CRUD)

- **Goal:** FR-2 + S5: `POST /api/v1/links` (optional auth, URL scheme http/https only, 7-char base62 via `secrets`, collision retry ≤ 5, Redis `link:{code}` populate TTL 1h, `short_url` built from `BASE_URL`), `GET /links` (auth; own links only, pagination per ADR-0013), `GET /links/{code}` (optional auth), `PATCH /links/{code}` (owner only per ADR-0013; updates title/is_active/expires_at; refreshes/deletes cache).
- **Prerequisites:** `2.3` complete.
- **Primary artifacts:** `app/utils/codes.py` (base62 7-char generator + collision retry helper), `app/services/link_service.py`, `app/schemas/link.py`, `app/api/links.py`, `tests/test_links.py` (scheme rejection `ftp`/`javascript`, invalid URL 422, anonymous vs authenticated creation, collision retry simulated, cache key set with TTL, list ownership/pagination, patch owner/non-owner/anonymous 403/unknown 404, expires_at handling UTC).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_links.py
  uv run pytest -q --cov=app/api --cov=app/services --cov-report=term-missing tests/test_auth.py tests/test_links.py tests/test_health.py | tail -n 5
  ```
- **Failure / rollback check:** If collisions loop forever, cap retries at 5 and surface 503/500 appropriately with error envelope; tests cover retries. If cache not invalidated on PATCH, fix before 2.5. Rollback: revert link files/tests.
- **Doc updates:** `docs/evidence/2.4-links.md`, `CHANGELOG.md`.

### [ ] 2.5 Redirect hot path with Redis cache-aside

- **Goal:** FR-3: `GET /{code}` registered after fixed routes; Redis `link:{code}` hit/miss (Postgres SELECT + cache populate TTL 1h); unknown → 404; inactive/expired → 410; return 302 `Location: original_url`; **no synchronous Postgres writes and no background threads/tasks**; tolerate Redis errors as cache miss (fail-open, ADR-0011); route excludes reserved/docs paths and accepts only single-segment codes.
- **Prerequisites:** `2.4` complete.
- **Primary artifacts:** `app/api/redirect.py`, `app/services/link_service.py` cache helpers updated, `app/main.py` router order, `tests/test_redirect.py` (302 Location; first request populates Redis and second served from cache (assert via Redis state / spy); Postgres miss fallback; 404 unknown; 410 inactive and expired; Redis-down fallback test; no DB write assertion on redirect path; route does not shadow `/docs`, `/healthz`, `/api/v1/...`).
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  uv run pytest -q tests/test_redirect.py
  # live smoke through compose API
  code=$(curl -fsS -X POST http://localhost:8000/api/v1/links -H 'Content-Type: application/json' -d '{"original_url":"https://example.com/redirect-smoke"}' | uv run python -c "import sys,json; print(json.load(sys.stdin)['code'])")
  test "$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8000/$code)" = "302"
  dc exec -T redis redis-cli -n 0 EXISTS "link:$code" | grep -qx 1
  ```
- **Failure / rollback check:** If any synchronous DB write exists in redirect path, remove it before proceeding (moved to Phase 3 enqueue). If cache refusal breaks redirect, ensure fail-open path logs warning and continues. Rollback: revert redirect route; creation endpoints remain.
- **Doc updates:** `docs/evidence/2.5-redirect.md`, `CHANGELOG.md`.

### [ ] 2.6 Rate limiting dependency (create + redirect)

- **Goal:** FR-8/S9: Redis counter `ratelimit:{scope}:{identity}:{window}` (60 s window) applied to `POST /links` (auth 60/min, anon 10/min per client IP from settings `RATE_LIMIT_CREATE_AUTH/ANON`) and redirect (`RATE_LIMIT_REDIRECT_PER_IP` default 6000/min per client IP); 429 error envelope with `Retry-After`; Redis errors fail-open (allow request, log warning).
- **Prerequisites:** `2.5` complete; `IP_HASH_SALT` available via `.env` for redirect client identity tests.
- **Primary artifacts:** `app/services/ratelimit.py` (parse `N/min` config, increment+expire atomic-ish pipeline, return retry-after), `app/api/deps.py` rate-limit dependencies, `app/api/links.py` + `app/api/redirect.py` wiring, `app/config.py` parsing additions, `tests/test_ratelimit.py` (anon 11th create 429 with `Retry-After` and `error.code=rate_limited`; auth 61st 429; window expiry resets; redirect limit configurable low threshold test; fail-open on Redis error; identity separated by scope/IP/user).
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  uv run pytest -q tests/test_ratelimit.py
  for i in $(seq 1 10); do test "$(curl -s -o /dev/null -w '%{http_code}' -X POST http://localhost:8000/api/v1/links -H 'Content-Type: application/json' -d '{"original_url":"https://example.com/rl"}')" = "201"; done
  test "$(curl -s -o /dev/null -w '%{http_code}' -X POST http://localhost:8000/api/v1/links -H 'Content-Type: application/json' -d '{"original_url":"https://example.com/rl"}')" = "429"
  curl -s -D - -o /dev/null -X POST http://localhost:8000/api/v1/links -H 'Content-Type: application/json' -d '{"original_url":"https://example.com/rl"}' | tr -d '\r' | grep -qi '^retry-after:'
  dc exec -T redis redis-cli -n 3 --scan --pattern 'ratelimit:*' | grep -q 'ratelimit:'
  ```
- **Failure / rollback check:** If counting is off-by-one or window never expires, fix TTL logic; never disable limiter to pass tests. Rollback: revert limiter dependency; endpoints remain (without limits).
- **Doc updates:** `docs/evidence/2.6-ratelimit.md`, `docs/RUNBOOK.md` rate-limit tuning placeholder note, `CHANGELOG.md`.

### [ ] 2.7 Phase 2 gate & evidence

- **Goal:** Demonstrate M1 acceptance end-to-end with smoke script, coverage gate, and clean lint/type checks.
- **Prerequisites:** `2.1`–`2.6` complete.
- **Primary artifacts:** `scripts/smoke-api.sh` (bash: register unique user → login → refresh → create links → redirect → cache key present → 404 unknown → PATCH deactivate → 410 → 11th anon create 429 → 204 logout/revoked; asserts HTTP codes/bodies without printing secrets), `docs/evidence/2.7-phase-2-gate.md` (coverage report summary, smoke output, commit SHA).
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  bash scripts/smoke-api.sh
  uv run pytest -q --cov=app.api --cov=app.services --cov-report=term-missing --cov-fail-under=80
  make lint typecheck test
  test -s docs/evidence/2.7-phase-2-gate.md
  ```
- **Failure / rollback check:** Coverage < 80% → add meaningful tests for uncovered branches (do not exclude modules/weaken gate); script failure → fix endpoint. Rollback: no destructive action; reset local volumes if DB state confuses smoke.
- **Doc updates:** `docs/evidence/2.7-phase-2-gate.md`, `CHANGELOG.md`, this file checkboxes `2.1`–`2.7`.

---

## Phase 3 — Async Click Ingestion (handoff M2)

### [ ] 3.1 Celery app configuration & request-id-aware Task base

- **Goal:** Celery app with handoff §11 config (broker DB1, results DB2, JSON only, UTC, `task_acks_late=True`, `worker_prefetch_multiplier=1`, `task_reject_on_worker_lost=True`, `broker_transport_options.visibility_timeout=3600`, bounded connect/publish timeouts per ADR-0011), base `Task` injecting `request_id` from task headers into logging contextvars, worker process logging hooks, structured task logs (`service`, `task_id`, `request_id`, `short_code` when bound).
- **Prerequisites:** `2.7` complete.
- **Primary artifacts:** `app/celery_app.py` (`celery_app`, `BaseTask`, `worker_process_init` logging setup, beat schedule placeholder dict), `app/logging_config.py` updates (worker/beat service names, task_id contextvar, header extraction helper), `tests/test_celery_app.py` (config assertions incl. `visibility_timeout == 3600`, serializer JSON, UTC; header `request_id` propagates into contextvar and log line when task runs; logging hooks don't emit non-JSON lines).
- **Verification:**
  ```bash
  uv run pytest -q tests/test_celery_app.py
  uv run python -c "from app.celery_app import celery_app as c; conf=c.conf; assert conf.timezone=='UTC'; assert conf.task_acks_late is True; assert conf.worker_prefetch_multiplier==1; assert conf.task_reject_on_worker_lost is True; assert conf.broker_transport_options['visibility_timeout']==3600; assert conf.task_serializer=='json'; assert conf.accept_content==['json']; print('celery-config-ok')"
  uv run ruff check app tests && uv run mypy app
  ```
- **Failure / rollback check:** If config assertions fail or eager/non-JSON serializers are enabled, fix before proceeding; visibility_timeout and idempotency risk documented in README step 7.6. Rollback: revert Celery app files.
- **Doc updates:** `docs/evidence/3.1-celery.md`, `CHANGELOG.md`.

### [ ] 3.2 `record_click` task (idempotent insert, retries, privacy)

- **Goal:** FR-4/Flow C: worker consumes `record_click(click_id, code, clicked_at, ip_hash, user_agent, referrer, request_id)` → resolve `short_url_id` by `short_code` (unknown → structured warning, ack no insert) → `INSERT INTO click_events (...) ON CONFLICT (click_id) DO NOTHING` → `autoretry_for=(OperationalError,)`, `max_retries=3`, `retry_backoff=True` → structured log with same `request_id`, `task_id`, `short_code`; `country` left NULL (GeoIP skipped ADR-0009); never log raw IP or user agent? (user agent allowed as stored field but not required in logs; never raw IP).
- **Prerequisites:** `3.1` complete.
- **Primary artifacts:** `app/tasks/__init__.py`, `app/tasks/clicks.py` (`record_click` binding to `BaseTask`; Postgres dialect `insert(...).on_conflict_do_nothing(index_elements=["click_id"])`), `tests/test_tasks.py` (run twice same `click_id` → exactly 1 row; distinct `click_id` → 2 rows; unknown code logs warning without insert/exception; simulated `OperationalError` triggers retry with configured policy up to 3; log output JSON carries task_id/request_id/short_code).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_tasks.py -k record_click
  ```
- **Failure / rollback check:** If duplicate insert raises unique violation instead of no-op, fix conflict clause; if retries loop infinitely, cap via `max_retries=3`. Rollback: revert task/tests (schema unchanged).
- **Doc updates:** `docs/evidence/3.2-record-click.md`, `CHANGELOG.md`.

### [ ] 3.3 Redirect enqueue wiring, broker-degradation & worker compose service

- **Goal:** Redirect handler computes `click_id` (UUID4), `clicked_at` (UTC), `ip_hash = sha256(client_ip + IP_HASH_SALT)`, enqueues `record_click` with `request_id` header via `apply_async(..., retry=False)` inside try/except; broker errors/timeouts log structured error with `request_id`/`short_code` and redirect still returns 302 (ADR-0011). Add worker service to compose. Ensure `ip_hash` uses trusted client IP (per ADR-0011) and `IP_HASH_SALT` mandatory in settings validation.
- **Prerequisites:** `2.6`, `3.1`, `3.2` complete.
- **Primary artifacts:** `app/utils/hashing.py` (`hash_ip`), `app/api/redirect.py` updated (enqueue; no synchronous DB write; raw IP never logged or passed), `app/config.py` (`IP_HASH_SALT` required, Celery URLs), `deploy/compose/docker-compose.dev.yml` (`worker` service: same image, `command: celery -A app.celery_app worker --loglevel=INFO --concurrency=4`, depends_on redis/postgres, env wiring), `tests/test_redirect.py` updated, `tests/test_enqueue.py` (task queued with right args/header; broker down/apply_async raises → 302 still returned, error log contains request_id/short_code, no raw IP; ip_hash deterministic sha256 hex; IP salt missing fails settings validation).
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  uv run pytest -q tests/test_redirect.py tests/test_enqueue.py tests/test_tasks.py
  dc exec -T worker celery -A app.celery_app inspect ping | grep -q pong
  code=$(curl -fsS -X POST http://localhost:8000/api/v1/links -H 'Content-Type: application/json' -d '{"original_url":"https://example.com/async-smoke"}' | uv run python -c "import sys,json; print(json.load(sys.stdin)['code'])")
  curl -s -o /dev/null -w '%{http_code}' http://localhost:8000/$code | grep -qx 302
  for i in $(seq 1 20); do rows=$(dc exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT count(*) FROM click_events e JOIN short_urls s ON s.id=e.short_url_id WHERE s.short_code='\''"$code"'\'';"'); test "$rows" -ge 1 && break; sleep 1; done; test "$rows" = "1"
  dc logs --no-log-prefix worker | grep -q '"task_id"'
  ```
- **Failure / rollback check:** If redirect blocks/hangs when Redis broker is stopped, add/tighten socket timeouts and retry settings; verify `dc stop redis` + redirect → 302 and error log (formal drill in 3.4/7.2). Rollback: keep redirect functional without enqueue (remove enqueue call, log) if Celery broken; re-enable after fix.
- **Doc updates:** `docs/evidence/3.3-enqueue.md`, `docs/ARCHITECTURE.md` §5 if Celery timeout values documented, `CHANGELOG.md`.

### [ ] 3.4 Phase 3 gate & evidence

- **Goal:** Demonstrate M2 acceptance: exactly one row per redirect, idempotent replay, request-id correlation API↔worker, redirect latency p99 < 150 ms locally; write reusable smoke script.
- **Prerequisites:** `3.1`–`3.3` complete.
- **Primary artifacts:** `scripts/smoke-clicks.sh` (creates link, performs ≥ 50 redirects, records latencies computing p95/p99 via `uv run python`, asserts p99 < 150 ms, waits for worker rows == redirects, replays one `record_click` synchronously in worker container to prove no duplicate via task invocation with same click_id? at minimum runs pytest idempotency test, correlates API redirect `X-Request-ID` with worker log line in `dc logs worker`), `docs/evidence/3.4-phase-3-gate.md`.
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  bash scripts/smoke-clicks.sh
  uv run pytest -q tests/test_tasks.py tests/test_redirect.py tests/test_enqueue.py
  test -s docs/evidence/3.4-phase-3-gate.md
  ```
- **Failure / rollback check:** p99 ≥ 150 ms → profile redirect path (no sync DB writes; check Celery publish latency/timeouts), fix and rerun; do not loosen the 150 ms assertion. Lost rows → worker logs/DB check; reset local volumes if stuck. Rollback none (compose only).
- **Doc updates:** `docs/evidence/3.4-phase-3-gate.md`, `CHANGELOG.md`, this file checkboxes `3.1`–`3.4`.

---

## Phase 4 — Analytics, Rollups & Exports (handoff M3 + M4)

### [ ] 4.1 Analytics service & cached stats endpoint

- **Goal:** FR-5/S6 + ADR-0010: `GET /api/v1/links/{code}/stats` returns `{total_clicks, unique_visitors, daily:[{day, clicks, uniques}], top_referrers, top_countries}` served only from `click_daily_rollup`, dimension rollups, and `short_urls.click_count_cached` (never scanning `click_events` at request time); cached JSON in Redis `stats:{code}` TTL 60 s; 404 unknown code; cache fail-open on Redis error.
- **Prerequisites:** `3.4` complete.
- **Primary artifacts:** `app/services/analytics_service.py` (reads rollups/counts; top 10 ordering clicks desc then label; visitor-days sum; 60 s cache get/set), `app/schemas/stats.py`, `app/api/links.py` route wired, `tests/test_stats.py` (seeded rollups produce exact response ordering/values; does not query `click_events` — verify via SQL spy or query count on click_events; cache set with TTL 60 and second call uses cached value; cache invalidation after TTL; unknown code 404; Redis error still returns DB-backed response).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_stats.py
  ```
- **Failure / rollback check:** If any request-time query touches `click_events`, redesign query to rollups before passing; if cache breaks responses when Redis down, wrap cache calls fail-open. Rollback: revert analytics route/service/tests.
- **Doc updates:** `docs/ARCHITECTURE.md` §3 if query semantics clarified; `docs/evidence/4.1-stats.md`, `CHANGELOG.md`.

### [ ] 4.2 `rollup_daily_clicks` task (advisory lock, watermark, idempotent recompute)

- **Goal:** FR-6/Flow D + ADR-0010: worker task acquires `pg_try_advisory_lock(<constant>)` (not acquired → log skip, return success), selects unrolled `click_events` (`rolled_up_at IS NULL AND clicked_at >= now() - interval '24 hours'`), derives affected `(short_url_id, UTC day)` pairs, recomputes exact counts/uniques and referrer/country counts for each affected day from `click_events`, upserts `click_daily_rollup` + dimension rollups, updates `short_urls.click_count_cached = SUM(click_daily_rollup.click_count)`, marks processed events `rolled_up_at = now()`, updates `rollup_state.last_run_at`, releases lock in `finally`; idempotent under repeat/concurrency/late events; single transaction per run.
- **Prerequisites:** `4.1` complete.
- **Primary artifacts:** `app/tasks/rollups.py` (`rollup_daily_clicks` on `BaseTask`), `tests/test_rollups.py` (N events → correct rollup rows + counts + dimension rollups + `rolled_up_at` set + `rollup_state.last_run_at` advanced; run twice → identical counts (no double count) and no re-marking; concurrent run with lock held → second returns skip without changes; new late event same day → recompute increases total/uniques correctly; events older than 24h unrolled are not processed and remain marked/unmarked as specified/logged; unknown/empty case no-op).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_rollups.py
  ```
- **Failure / rollback check:** If rerun double counts, fix to recompute per affected day rather than add deltas; if lock not released on exception, verify `finally` release. Rollback: delete task/tests (derived tables remain valid schema).
- **Doc updates:** `docs/evidence/4.2-rollups.md`, `docs/ARCHITECTURE.md` §5 Flow D if exact constants/ordering recorded, `CHANGELOG.md`.

### [ ] 4.3 Celery Beat schedule & compose beat service

- **Goal:** Beat runs `rollup_daily_clicks` every 300 s (UTC), singleton-compatible deployment config documented; add compose `beat` service (same image, `command: celery -A app.celery_app beat --loglevel=INFO`), Beat logs JSON and includes service `beat`.
- **Prerequisites:** `4.2` complete.
- **Primary artifacts:** `app/celery_app.py` (`beat_schedule = {"rollup-daily-clicks": {"task": "app.tasks.rollups.rollup_daily_clicks", "schedule": 300.0}}`), `deploy/compose/docker-compose.dev.yml` (`beat` service), `tests/test_celery_app.py` updated (schedule key/task/interval; beat logging service name), docs note that k8s Beat deployment uses replicas 1 + `Recreate`.
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_celery_app.py
  uv run python -c "from app.celery_app import celery_app; e=celery_app.conf.beat_schedule['rollup-daily-clicks']; assert e['task']=='app.tasks.rollups.rollup_daily_clicks' and float(e['schedule'])==300.0; print('beat-ok')"
  timeout 330 bash -c 'until dc logs --no-log-prefix beat | grep -q "Sending due task rollup_daily_clicks"; do sleep 5; done'
  ```
  (The timeout check waits up to 5.5 minutes for a real scheduled dispatch; record tick timestamp in evidence.)
- **Failure / rollback check:** If Beat logs non-JSON or wrong interval, fix config; if task name unresolved, correct dotted path and rerun. Rollback: revert beat service/schedule (worker task still callable manually).
- **Doc updates:** `docs/evidence/4.3-beat.md`, `CHANGELOG.md`.

### [ ] 4.4 MinIO storage wrapper (boto3, path-style, split endpoints)

- **Goal:** S8 foundation + ADR-0016: `app/services/storage.py` wraps boto3 S3 client (endpoint `MINIO_ENDPOINT`, path-style addressing, signature v4, region default, ensure bucket `reports` private idempotently), put/get object helpers, presign GET with public-endpoint signer (`MINIO_PUBLIC_ENDPOINT`, TTL 3600 s), never log full URLs/credentials.
- **Prerequisites:** `4.3` complete.
- **Primary artifacts:** `app/services/storage.py`, `tests/test_storage.py` (bucket exists/ensure idempotent; put/get roundtrip; presigned URL host uses `MINIO_PUBLIC_ENDPOINT`, contains `X-Amz-Expires=3600`, GET returns bytes; presign does not log URL; missing bucket auto-ensured in test bucket; object keys deterministic).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_storage.py
  uv run pytest -q tests/test_storage.py -k presign
  ```
- **Failure / rollback check:** If presigned URL still uses internal endpoint, split signer client; if MinIO unreachable, check compose health/credentials. Rollback: revert storage module/tests (no schema impact).
- **Doc updates:** `docs/evidence/4.4-storage.md`, `CHANGELOG.md`.

### [ ] 4.5 Export task & export endpoints

- **Goal:** FR-7/Flow E: `POST /api/v1/links/{code}/export` → validates link exists, enqueues `export_report(short_code, task_id, request_id)`, stores `export:{task_id}` metadata TTL 24 h, returns `202 {task_id}`; worker builds CSV from rollups (`day,clicks,unique_visitors` header + one row per rollup day), uploads to `reports/exports/{code}/{task_id}.csv`, stores `{status:"success", download_url}` in Celery result (URL never logged); `GET /api/v1/exports/{task_id}` maps metadata/Celery states to `{status, download_url?}` (pending/started/success/failure; unknown/expired 404).
- **Prerequisites:** `4.4` complete.
- **Primary artifacts:** `app/tasks/exports.py`, `app/api/exports.py`, `app/schemas/export.py`, `app/api/links.py` (export route), `app/config.py` public endpoint setting, `tests/test_exports.py` (POST 202 returns UUID task_id and enqueues with request header; unknown link 404; task writes valid CSV object at exact key, header + rows match rollups, presigned URL downloads CSV with header+rows; result status success includes download_url; failure state → failure without URL; unknown/expired task_id 404; logs never contain presigned URL query/signature).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_exports.py
  uv run pytest -q tests/test_exports.py -k csv
  ```
- **Failure / rollback check:** If CSV key differs from `exports/{code}/{task_id}.csv` or URL expired early/signature mismatch, fix storage/presign; ensure task idempotently overwrites same key. Rollback: revert export files/routes.
- **Doc updates:** `docs/evidence/4.5-exports.md`, `CHANGELOG.md`.

### [ ] 4.6 Phase 4 gate & evidence

- **Goal:** Demonstrate M3+M4 acceptance on compose: N redirects → worker → rollup (idempotent) → stats == N → export poll success → presigned CSV matches; Beat schedule active.
- **Prerequisites:** `4.1`–`4.5` complete.
- **Primary artifacts:** `scripts/smoke-analytics.sh` (register/login or anonymous link; N=25 valid redirects; wait until `click_events` rows == N; run `rollup_daily_clicks` synchronously in worker container `dc exec -T worker python -c "from app.tasks.rollups import rollup_daily_clicks; rollup_daily_clicks()"`; assert stats total_clicks == N; run rollup twice → stats unchanged; POST export → poll GET until success (timeout) → `curl` presigned URL → verify CSV header `day,clicks,unique_visitors` and sum clicks == N; verify object exists in MinIO via API container boto3 `head_object`; verify worker/api logs do not contain `X-Amz-Signature`), `docs/evidence/4.6-phase-4-gate.md`.
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  bash scripts/smoke-analytics.sh
  make lint typecheck test
  test -s docs/evidence/4.6-phase-4-gate.md
  ```
- **Failure / rollback check:** Any mismatch blocks Phase 5; debug with worker/API logs; reset local volumes for clean run. Do not relax asserts/checks. Rollback: none needed (compose local).
- **Doc updates:** `docs/evidence/4.6-phase-4-gate.md`, `CHANGELOG.md`, this file checkboxes `4.1`–`4.6`.

---

## Phase 5 — Kubernetes Platform Deployment (handoff M6)

> **Dependency rule:** cluster/provisioning (`5.1`) happens before any manifests (`5.2+`). Pod-kill/rolling-update chaos checks from handoff M6 acceptance are deferred to `7.3` per ADR-0004.

### [ ] 5.1 Provision kind cluster, ingress-nginx & metrics-server

- **Goal:** Single-node kind cluster `hoprelay` in WSL2 with host ports 80/443 mapped, pinned ingress-nginx and metrics-server installed and Ready — no app manifests yet. Apply WSL memory advice from 1.2 before starting (`%UserProfile%\.wslconfig`, `wsl --shutdown`).
- **Prerequisites:** `4.6` complete; `make dev-down` run (do not run compose + kind together, ADR-0003); kind + kubectl installed in WSL2 via pinned releases (`kind` and `kubectl` binaries pinned, recorded in evidence; install during this step if missing).
- **Primary artifacts:** `deploy/k8s/kind/kind-config.yaml` (cluster name `hoprelay`, control-plane role labels for ingress-ready, `extraPortMappings` host 80→container 80, 443→443; single node), `scripts/k8s-cluster-up.sh` (idempotent: create kind cluster if absent, install pinned ingress-nginx kind manifest & metrics-server with `--kubelet-insecure-tls` arg patch for kind, wait rollouts), `docs/evidence/5.1-k8s-cluster.md` (versions pinned: kind, kubectl, ingress-nginx, metrics-server).
- **Verification:**
  ```bash
  bash scripts/k8s-cluster-up.sh
  kind get clusters | grep -qx hoprelay
  kubectl config current-context | grep -qx kind-hoprelay
  kubectl get nodes | grep -q 'Ready'
  kubectl -n ingress-nginx rollout status deploy/ingress-nginx-controller --timeout=180s
  kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s
  kubectl top nodes
  ```
- **Failure / rollback check:** If kind create fails due to memory/ports/Docker → inspect `docker info`, stop compose stack, document WSL memory config; do not proceed. Rollback: `kind delete cluster --name hoprelay`. Port 80/443 occupied in WSL → free or record alternative (would require ADR).
- **Doc updates:** `docs/evidence/5.1-k8s-cluster.md`, `docs/RUNBOOK.md` §Cluster bring-up (version pins), ADR-0006/0012 pinned versions note if needed, `CHANGELOG.md`.

### [ ] 5.2 Kubernetes base: namespace, ConfigMap, Secret template, ServiceAccounts/RBAC

- **Goal:** Namespace `hoprelay` with non-sensitive ConfigMap (handoff §13 + ADR-0015/0016 keys; `MINIO_PUBLIC_ENDPOINT=http://localhost:9000` for kind port-forward verification; `FORWARDED_ALLOW_IPS` configured in 5.7), placeholders-only Secret template, dev-only Secret generator, least-privilege ServiceAccounts (`api-sa`, `worker-sa`, `beat-sa`, `migrate-sa`) with no API permissions beyond what's needed.
- **Prerequisites:** `5.1` complete.
- **Primary artifacts:** `deploy/k8s/base/namespace.yaml`, `deploy/k8s/base/configmap.yaml`, `deploy/k8s/base/secret.example.yaml` (placeholders `REPLACE_ME` only — never real values), `deploy/k8s/base/serviceaccounts.yaml`, `deploy/k8s/base/rbac.yaml` (no broad roles; `automountServiceAccountToken: false` where not needed), `scripts/k8s-secrets-dev.sh` (creates/updates Secret `hoprelay-secrets` from local `.env`/generated random values; prints no values), `.gitignore` covers local secret outputs.
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/base/namespace.yaml -f deploy/k8s/base/configmap.yaml -f deploy/k8s/base/serviceaccounts.yaml -f deploy/k8s/base/rbac.yaml
  grep -q 'REPLACE_ME' deploy/k8s/base/secret.example.yaml
  bash scripts/k8s-secrets-dev.sh
  kubectl -n hoprelay get configmap hoprelay-config
  kubectl -n hoprelay get secret hoprelay-secrets
  for k in DATABASE_URL JWT_SECRET IP_HASH_SALT MINIO_ACCESS_KEY MINIO_SECRET_KEY; do kubectl -n hoprelay get secret hoprelay-secrets -o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}' | grep -qx "$k"; done
  kubectl -n hoprelay get sa api-sa worker-sa beat-sa migrate-sa --no-headers | wc -l | grep -qx 4
  kubectl -n hoprelay get deploy,statefulset,pod --no-headers 2>/dev/null | wc -l | grep -qx 0
  ```
- **Failure / rollback check:** If secret generator ever prints values → fix immediately and rotate dev secret; committed manifests must stay placeholder-only. Rollback: `kubectl delete namespace hoprelay` (after base created).
- **Doc updates:** `docs/evidence/5.2-k8s-base.md`, `docs/RUNBOOK.md` §Secrets dev regeneration, `CHANGELOG.md`.

### [ ] 5.3 In-cluster dev backing services: Postgres, Redis, MinIO (+ bucket init)

- **Goal:** Dev/test-only StatefulSets with PVCs, headless Services, resource requests/limits sized for 8 GB host (ADR-0003), Redis `appendonly yes`, MinIO pinned tag + bucket init Job creating private `reports`; names/services `postgres:5432`, `redis:6379`, `minio:9000`, pods `postgres-0`, `redis-0`, `minio-0`.
- **Prerequisites:** `5.2` complete.
- **Primary artifacts:** `deploy/k8s/backing/postgres.yaml`, `deploy/k8s/backing/redis.yaml`, `deploy/k8s/backing/minio.yaml`, `deploy/k8s/backing/minio-init-job.yaml` (uses `MINIO_ROOT_USER/PASSWORD` from Secret/Secret refs; creates bucket `reports`), `deploy/k8s/backing/networkpolicies.yaml` (default-deny baseline for backing services; allow only API/worker/migrate/beat/kibana/fluent-bit as architecture §4 requires — Fluent Bit/kibana rules can be added in Phase 6 but base rules now include placeholders? Do not apply references to absent labels; keep Phase 6 adds its policies, base here covers API/worker/migrate/beat labels known).
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/backing/postgres.yaml -f deploy/k8s/backing/redis.yaml -f deploy/k8s/backing/minio.yaml -f deploy/k8s/backing/networkpolicies.yaml
  for s in postgres redis minio; do kubectl -n hoprelay rollout status statefulset/$s --timeout=240s; done
  kubectl -n hoprelay get pvc --no-headers | grep -c Bound | grep -qv '^0$'
  kubectl -n hoprelay delete job minio-init --ignore-not-found
  kubectl apply -f deploy/k8s/backing/minio-init-job.yaml
  kubectl -n hoprelay wait --for=condition=complete job/minio-init --timeout=180s
  kubectl -n hoprelay exec -T postgres-0 -- sh -c 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"' | grep -q accepting
  kubectl -n hoprelay exec -T redis-0 -- redis-cli ping | grep -qx PONG
  kubectl -n hoprelay logs job/minio-init | tail -n 5
  ```
- **Failure / rollback check:** Pending PVC → check default StorageClass (`kubectl get sc`); OOM/crash → reduce/verify requests/limits; MinIO init failures → inspect job logs; fix manifests. Rollback: `kubectl delete -f deploy/k8s/backing/` then reapply.
- **Doc updates:** `docs/evidence/5.3-k8s-backing.md`, `docs/RUNBOOK.md` backing notes, `CHANGELOG.md`.

### [ ] 5.4 Image build/load workflow & migration Job

- **Goal:** Deterministic local image pipeline (`hoprelay:local` built by script with pinned tag, loaded into kind via `kind load docker-image`) and Kubernetes **Job** running `alembic upgrade head` (handoff M6/Q10: ordered before API rollout; script deletes/recreates Job since Job specs are immutable; restartPolicy Never/backoffLimit bounded).
- **Prerequisites:** `5.3` complete (Postgres reachable).
- **Primary artifacts:** `scripts/build-image.sh` (builds `deploy/docker/Dockerfile` tag `${IMAGE_TAG:-hoprelay:local}`; no `:latest`; `kind load docker-image "$IMAGE_TAG" --name hoprelay`), `deploy/k8s/migrate-job.yaml` (ServiceAccount `migrate-sa`, envFrom ConfigMap/Secret, command `alembic upgrade head`, resources/backoffLimit, image `hoprelay:local` with `imagePullPolicy: IfNotPresent`), `.image-tag` optional local artifact gitignored, `scripts/k8s-migrate.sh` (delete old Job ignore-not-found then apply and wait for complete, fails on job failure printing logs; used by dev-up).
- **Verification:**
  ```bash
  bash scripts/build-image.sh
  docker exec hoprelay-control-plane crictl images | grep -q 'hoprelay'
  bash scripts/k8s-migrate.sh
  kubectl -n hoprelay get job migrate -o jsonpath='{.status.succeeded}' | grep -qx 1
  kubectl -n hoprelay logs job/migrate | tail -n 3 | grep -qi 'running upgrade'
  kubectl -n hoprelay exec -T postgres-0 -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT version_num FROM alembic_version;"' | grep -qE '^[0-9a-f]{4,}'
  ```
- **Failure / rollback check:** If migrate Job fails (DB creds/connectivity/migration error) → inspect `kubectl -n hoprelay logs job/migrate`; delete job and rerun after fix; never run migrations on API pod startup. If kind image missing → re-run load; verify `imagePullPolicy`. Rollback: delete Job; schema downgrade only intentionally (`alembic downgrade` via job override, record in evidence).
- **Doc updates:** `docs/evidence/5.4-image-migrate.md`, `docs/RUNBOOK.md` §Deploy order/rollback, `CHANGELOG.md`.

### [ ] 5.5 API Deployment, Service, probes, rollout policy, PDB, HPA, topology spread, NetworkPolicy

- **Goal:** Handoff §15 API workload: Deployment replicas 2 (`RollingUpdate maxUnavailable: 0, maxSurge: 1`), startup `/startupz` (failureThreshold 30, period 2), readiness `/readyz` (period 5, timeout 2), liveness `/healthz` (period 10, failureThreshold 3), `preStop` sleep 5, `terminationGracePeriodSeconds: 30`, non-root UID 10001, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, drop ALL caps, `/tmp` `emptyDir`, resource requests/limits; Service; PDB `minAvailable: 1`; HPA 2–10 CPU 70%; topology spread `maxSkew: 1` (`ScheduleAnyway` for single-node kind); ServiceAccount `api-sa`; NetworkPolicy ingress only from ingress-nginx namespace, egress DNS + Postgres/Redis/MinIO. Sidecar-free single container.
- **Prerequisites:** `5.4` complete.
- **Primary artifacts:** `deploy/k8s/api/deployment.yaml`, `deploy/k8s/api/service.yaml`, `deploy/k8s/api/pdb.yaml`, `deploy/k8s/api/hpa.yaml`, `deploy/k8s/api/networkpolicy.yaml`, `tests/test_manifests.py` (YAML manifest assertions; add `pyyaml` to the dev dependency group and refresh `uv.lock` in this step if absent; verifies probes, securityContext, PDB, HPA bounds, no `:latest`, replicas/strategy).
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/api/
  kubectl -n hoprelay rollout status deploy/api --timeout=240s
  test "$(kubectl -n hoprelay get deploy api -o jsonpath='{.spec.replicas}')" = "2"
  test "$(kubectl -n hoprelay get pdb api-pdb -o jsonpath='{.spec.minAvailable}')" = "1"
  kubectl -n hoprelay get hpa api-hpa
  test "$(kubectl -n hoprelay get deploy api -o jsonpath='{.spec.template.spec.containers[0].securityContext.readOnlyRootFilesystem}')" = "true"
  test "$(kubectl -n hoprelay get deploy api -o jsonpath='{.spec.template.spec.containers[0].securityContext.runAsNonRoot}')" = "true"
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/api 18000:8000 >/tmp/api-pf.log 2>&1 & PF_PID=$!
  for i in $(seq 1 15); do curl -fsS http://127.0.0.1:18000/healthz >/dev/null && break; sleep 1; done
  curl -fsS http://127.0.0.1:18000/healthz | grep -q '"status":"ok"'
  curl -fsS http://127.0.0.1:18000/readyz | grep -q '"status":"ready"'
  kill $PF_PID
  uv run pytest -q tests/test_manifests.py
  ```
- **Failure / rollback check:** CrashLoopBackOff → `kubectl -n hoprelay describe pod -l app=api` and logs (check env/DB/Redis DNS and secrets); readiness failing → service connectivity/NetworkPolicy labels; if `/startupz` fails → migration not run. Rollback: `kubectl -n hoprelay delete -f deploy/k8s/api/`; re-run `5.4` before retry.
- **Doc updates:** `docs/evidence/5.5-api-workload.md`, `docs/ARCHITECTURE.md` §7 if resource numbers differ, `CHANGELOG.md`.

### [ ] 5.6 Worker & Beat Deployments, worker HPA fallback, NetworkPolicies

- **Goal:** Worker Deployment replicas 1 (same image, `command: celery -A app.celery_app worker --loglevel=INFO --concurrency=4`, non-root/RO-FS/tmp, resources) + HPA CPU fallback 1–4 (KEDA `ST.1` stretch); Beat Deployment replicas 1 `strategy: Recreate` (same image, `command: celery -A app.celery_app beat --loglevel=INFO`, non-root/RO-FS/tmp); ServiceAccounts; NetworkPolicies: worker egress DNS+Postgres+Redis+MinIO, Beat egress DNS+Redis only. No Service needed for worker/beat.
- **Prerequisites:** `5.5` complete.
- **Primary artifacts:** `deploy/k8s/worker/deployment.yaml`, `deploy/k8s/worker/hpa.yaml`, `deploy/k8s/worker/networkpolicy.yaml`, `deploy/k8s/beat/deployment.yaml`, `deploy/k8s/beat/networkpolicy.yaml`, `tests/test_manifests.py` updated (Beat replicas==1 + Recreate; worker HPA bounds; security contexts; netpol selectors).
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/worker/ -f deploy/k8s/beat/
  kubectl -n hoprelay rollout status deploy/worker --timeout=240s
  kubectl -n hoprelay rollout status deploy/beat --timeout=240s
  test "$(kubectl -n hoprelay get deploy beat -o jsonpath='{.spec.replicas}')" = "1"
  test "$(kubectl -n hoprelay get deploy beat -o jsonpath='{.spec.strategy.type}')" = "Recreate"
  kubectl -n hoprelay get hpa worker-hpa
  kubectl -n hoprelay logs deploy/beat --tail=30 | grep -qi 'beat'
  kubectl -n hoprelay logs deploy/worker --tail=30 | grep -qi 'celery'
  uv run pytest -q tests/test_manifests.py
  ```
- **Failure / rollback check:** Worker crash → logs (broker URL/secret missing, permissions); if Beat logs show duplicate scheduler or replicas > 1, fix manifest immediately; NetworkPolicy blocking worker → inspect policy selectors/namespace labels and test via logs/DB row check. Rollback: delete `worker/` & `beat/` dirs manifests.
- **Doc updates:** `docs/evidence/5.6-worker-beat.md`, `docs/RUNBOOK.md` scaling notes (Beat never >1), `CHANGELOG.md`.

### [ ] 5.7 API Ingress & trusted proxy/client-IP configuration

- **Goal:** Ingress (`ingressClassName: nginx`) routing host `hoprelay.local` `/` → `api:8000`; configure API args/env for trusted proxy headers per ADR-0011 (`--proxy-headers --forwarded-allow-ips=<ingress-nginx pod CIDR>` or exact pod IP range discovered/pinned in manifest; for kind ingress-nginx pods get IPs from `kubectl -n ingress-nginx get pods -o jsonpath`; document deterministic value/flag in deployment) so client IP for rate limit/ip_hash is the real `X-Forwarded-For` client address, not ingress pod IP; document port-forward MinIO note (4.5/5.9).
- **Prerequisites:** `5.6` complete; API ingress NetworkPolicy allows only ingress-nginx namespace.
- **Primary artifacts:** `deploy/k8s/ingress/api-ingress.yaml`, `deploy/k8s/api/deployment.yaml` updated args/env for proxy trust (documented in evidence with chosen CIDR), `tests/test_manifests.py` updated (ingress host/backend, args present), `docs/evidence/5.7-ingress.md`.
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/ingress/api-ingress.yaml -f deploy/k8s/api/deployment.yaml
  kubectl -n hoprelay rollout status deploy/api --timeout=240s
  curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/healthz | grep -q '"status":"ok"'
  curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz | grep -q '"status":"ready"'
  test "$(curl -s -o /dev/null -w '%{http_code}' --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/docs)" = "200"
  curl -fsS --resolve hoprelay.local:80:127.0.0.1 -H 'X-Request-ID: valid-req-12345' -D - -o /dev/null http://hoprelay.local/healthz | tr -d '\r' | grep -qi '^x-request-id: valid-req-12345'
  uv run pytest -q tests/test_manifests.py
  ```
- **Failure / rollback check:** 502/503 via ingress → check Service endpoints/ingress class/NetworkPolicy; request IDs not preserved → fix middleware/header pass-through; client IP shown as ingress pod in rate limiting/log tests → fix trusted proxy config in manifest (verify with a spoof attempt in 7.4). Rollback: delete ingress manifest & revert deployment args; port-forward path remains for local API.
- **Doc updates:** `docs/evidence/5.7-ingress.md`, `docs/ARCHITECTURE.md` §4 trust boundary note if CIDR detail added, `CHANGELOG.md`.

### [ ] 5.8 Ordered bring-up/tear-down scripts

- **Goal:** Single entrypoint scripts implementing documented apply order: cluster (if absent) → base → backing → image build/load → migrate Job → api/worker/beat → ingress (logging added in 6.2–6.3/6.6); tear-down removes namespace resources (option `--delete-cluster` deletes kind cluster); idempotent reruns safe; Makefile targets `k8s-up`/`k8s-down`.
- **Prerequisites:** `5.1`–`5.7` complete.
- **Primary artifacts:** `scripts/dev-up.sh` (uses `scripts/k8s-cluster-up.sh`, applies manifests in order, calls `scripts/k8s-migrate.sh`, waits for rollouts, fails fast with helpful logs), `scripts/dev-down.sh` (default deletes namespace `hoprelay` workloads/volumes? deletes namespace including PVCs; `--delete-cluster` calls `kind delete cluster --name hoprelay`), `Makefile` (`k8s-up`, `k8s-down` targets), `docs/evidence/5.8-scripts.md` (clean-cluster timing record).
- **Verification:**
  ```bash
  kind delete cluster --name hoprelay 2>/dev/null || true
  time bash scripts/dev-up.sh
  curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/readyz | grep -q '"status":"ready"'
  test "$(kubectl -n hoprelay get pods --no-headers | grep -v Running | grep -vc Completed || true)" = "0"
  bash scripts/dev-down.sh
  ! kubectl get namespace hoprelay >/dev/null 2>&1
  ```
- **Failure / rollback check:** Scripts must `set -euo pipefail`; on failure print failing stage and relevant `kubectl -n hoprelay get pods`/events; rollback via `scripts/dev-down.sh` + cluster delete if wedged. If order violated (API before migration) fix script.
- **Doc updates:** `docs/evidence/5.8-scripts.md`, `docs/RUNBOOK.md` §Bring-up/tear-down (real commands), `CHANGELOG.md`.

### [ ] 5.9 Phase 5 gate & evidence

- **Goal:** Demonstrate M6 platform acceptance on kind (minus chaos checks deferred to 7.3): fresh cluster → all Ready → `/readyz` 200 via Ingress → full API flow inside kind (register→login→create→redirect→click_events row→rollup→stats→export→presigned CSV download via port-forwarded MinIO with `MINIO_PUBLIC_ENDPOINT=http://localhost:9000`), Beat singleton config verified.
- **Prerequisites:** `5.8` complete.
- **Primary artifacts:** `scripts/smoke-kind.sh` (through `hoprelay.local`: register unique user → login → create link → redirect → capture X-Request-ID → wait for `click_events` row via `kubectl exec postgres-0 psql` → trigger rollup synchronously via worker pod → stats total ≥1 → export → poll success → port-forward svc/minio 9000 → download presigned URL CSV (with `curl --resolve` if host localhost) verify header `day,clicks,unique_visitors` → cleanup port-forward), `docs/evidence/5.9-phase-5-gate.md`.
- **Verification:**
  ```bash
  kind delete cluster --name hoprelay 2>/dev/null || true
  bash scripts/dev-up.sh
  bash scripts/smoke-kind.sh
  test "$(kubectl -n hoprelay get deploy beat -o jsonpath='{.spec.replicas}')" = "1"
  kubectl -n hoprelay get pods
  test -s docs/evidence/5.9-phase-5-gate.md
  uv run pytest -q tests/test_manifests.py
  ```
- **Failure / rollback check:** Any flow failure blocks Phase 6; debug via pod logs/events; reset via `./scripts/dev-down.sh && kind delete cluster --name hoprelay` and rerun `dev-up.sh`. Pod-kill/rolling update tests NOT required here — recorded as deferred to 7.3. Rollback: delete namespace/cluster.
- **Doc updates:** `docs/evidence/5.9-phase-5-gate.md`, `CHANGELOG.md`, this file checkboxes `5.1`–`5.9`.

---

## Phase 6 — Observability & Logging Pipeline (handoff M5)

### [ ] 6.1 Log contract & redaction audit hardening

- **Goal:** Verify/enforce NFR-5/C4 across API, worker, Beat: one JSON object per line on stdout with mandatory fields (`timestamp`, `level`, `service`, `logger`, `message`, `request_id`; workers add `task_id`; `short_code` when relevant); service values `api|worker|beat`; `X-Request-ID` validation/regeneration; no uvicorn default access log with raw IP; redaction blocks passwords, JWTs/refresh tokens, `Authorization` headers, raw IPs, presigned URL query strings (`X-Amz-*`). No app → Elasticsearch calls.
- **Prerequisites:** `5.9` complete (also compose unit tests runnable).
- **Primary artifacts:** `app/logging_config.py` final redaction/field enforcement, `app/api/redirect.py`/task modules log calls audited (request_id/task_id/short_code present), `tests/test_logging.py` updated, `tests/test_redaction.py` (capture logs from representative API + worker + beat runs; assert every line `json.loads` succeeds and has required keys; malformed X-Request-ID regenerated; sentinel secrets placed in inputs never appear in captured logs; presigned URL signature/key never logged; regex for IPv4 not present in app log fields; test no module imports elasticsearch client).
- **Verification:**
  ```bash
  make dev-up
  uv run pytest -q tests/test_logging.py tests/test_redaction.py
  dc logs --no-log-prefix api | grep -m1 '^{' | uv run python -c "import sys,json; d=json.loads(sys.stdin.read()); assert {'timestamp','level','service','logger','message','request_id'} <= d.keys(), d.keys(); assert d['service']=='api'"
  dc logs --no-log-prefix worker | grep -m1 '"service"' | uv run python -c "import sys,json; d=json.loads(sys.stdin.read()); assert d['service']=='worker'"
  ```
- **Failure / rollback check:** Any non-JSON line or missing field → fix at source (logger config, uvicorn/access-log disabled, Celery hooks); any leaked secret/IP → fix redaction and add regression test before continuing. Rollback: revert logging changes; do not disable JSON logging.
- **Doc updates:** `docs/evidence/6.1-log-contract.md`, `docs/ARCHITECTURE.md` §8 if fields change, `CHANGELOG.md`.

### [ ] 6.2 Elasticsearch 8 + Kibana 8 dev manifests

- **Goal:** ADR-0007 plain manifests (no ECK): ES single-node StatefulSet (`discovery.type=single-node`, `xpack.security.enabled=false` dev-only comment, `ES_JAVA_OPTS=-Xms512m -Xmx512m`, replicas 0 index setting, PVC, resources sized to host), Service `elasticsearch:9200`; Kibana Deployment + Service `kibana:5601`, `ELASTICSEARCH_HOSTS=http://elasticsearch:9200`, resources; dev-only exposure via port-forward only (no public ingress); NetworkPolicies allow Fluent Bit/Kibana → ES (and operator port-forward unaffected), Kibana ingress none.
- **Prerequisites:** `6.1` complete.
- **Primary artifacts:** `deploy/k8s/backing/elasticsearch.yaml`, `deploy/k8s/backing/kibana.yaml`, `deploy/k8s/backing/networkpolicies-observability.yaml` (ES/Kibana policies), `scripts/dev-up.sh` updated to apply after backing services (before Fluent Bit), `tests/test_manifests.py` updated (heap 512m, single-node, security disabled explicitly commented dev-only, no `:latest`), `docs/evidence/6.2-es-kibana.md`.
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/backing/elasticsearch.yaml -f deploy/k8s/backing/kibana.yaml -f deploy/k8s/backing/networkpolicies-observability.yaml
  kubectl -n hoprelay rollout status statefulset/elasticsearch --timeout=360s
  kubectl -n hoprelay rollout status deploy/kibana --timeout=360s
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/elasticsearch 19200:9200 >/tmp/es-pf.log 2>&1 & ES_PID=$!
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/kibana 15601:5601 >/tmp/kibana-pf.log 2>&1 & KB_PID=$!
  trap 'kill $ES_PID $KB_PID 2>/dev/null || true' EXIT
  for i in $(seq 1 30); do curl -fsS http://127.0.0.1:19200/_cluster/health >/dev/null 2>&1 && break; sleep 2; done
  curl -fsS http://127.0.0.1:19200/_cluster/health | grep -q '"number_of_nodes":1'
  for i in $(seq 1 30); do curl -fsS http://127.0.0.1:15601/api/status >/dev/null 2>&1 && break; sleep 2; done
  curl -fsS http://127.0.0.1:15601/api/status | grep -q 'version'
  kill $ES_PID $KB_PID
  ```
- **Failure / rollback check:** ES CrashLoop/OOM → verify heap/resource limits/`vm.max_map_count` (kind node may need privileged init container or pod securityContext sysctl; apply documented fix in manifest; record in evidence); Kibana waiting on ES → retry/readiness probe. Rollback: delete ES/Kibana manifests (app unaffected).
- **Doc updates:** `docs/evidence/6.2-es-kibana.md`, `docs/RUNBOOK.md` dev observability access via port-forward, `CHANGELOG.md`.

### [ ] 6.3 Fluent Bit DaemonSet, ConfigMap & RBAC

- **Goal:** Fluent Bit DaemonSet on all nodes (tolerations for all taints, mounts `/var/log/containers` and `/var/log/pods` read-only) with ConfigMap: `[INPUT] tail` container logs, `[FILTER] kubernetes` merge log + enrich metadata, restrict shipping to namespace `hoprelay`, remove `kubernetes.pod_ip` (no raw IPs in log docs), `[OUTPUT] es` to `elasticsearch.hoprelay.svc:9200` with daily index `hoprelay-logs-%Y.%M.%D` (Logstash_Format/Prefix) and ES 8 compatible settings; ServiceAccount + minimal ClusterRole (get/list/watch pods, namespaces) + ClusterRoleBinding.
- **Prerequisites:** `6.2` complete.
- **Primary artifacts:** `deploy/k8s/logging/fluent-bit-rbac.yaml`, `deploy/k8s/logging/fluent-bit-configmap.yaml`, `deploy/k8s/logging/fluent-bit-daemonset.yaml`, `deploy/k8s/logging/networkpolicy.yaml` (Fluent Bit egress DNS + ES 9200), `scripts/dev-up.sh` updated to apply logging after app workloads, `docs/evidence/6.3-fluent-bit.md`.
- **Verification:**
  ```bash
  kubectl apply -f deploy/k8s/logging/fluent-bit-rbac.yaml -f deploy/k8s/logging/fluent-bit-configmap.yaml -f deploy/k8s/logging/fluent-bit-daemonset.yaml -f deploy/k8s/logging/networkpolicy.yaml
  kubectl -n hoprelay rollout status ds/fluent-bit --timeout=240s
  curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/healthz >/dev/null
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/elasticsearch 19200:9200 >/tmp/es-pf.log 2>&1 & ES_PID=$!
  trap 'kill $ES_PID 2>/dev/null || true' EXIT
  for i in $(seq 1 30); do curl -fsS http://127.0.0.1:19200/_cat/indices/hoprelay-logs-* >/dev/null 2>&1 && curl -fsS http://127.0.0.1:19200/_cat/indices/hoprelay-logs-* | grep -q 'hoprelay-logs-' && break; curl -fsS --resolve hoprelay.local:80:127.0.0.1 http://hoprelay.local/healthz >/dev/null; sleep 3; done
  curl -fsS http://127.0.0.1:19200/_cat/indices/hoprelay-logs-* | grep -q 'hoprelay-logs-'
  kubectl -n hoprelay logs ds/fluent-bit --tail=20
  kill $ES_PID
  ```
- **Failure / rollback check:** No index created → inspect Fluent Bit logs (RBAC, mount paths, ES reachability/NetworkPolicy, namespace grep filter); ES 8 mapping/type errors → adjust `Suppress_Type_Name`/output options; fix and re-verify. Rollback: delete Fluent Bit manifests (app unaffected).
- **Doc updates:** `docs/evidence/6.3-fluent-bit.md`, `CHANGELOG.md`.

### [ ] 6.4 ILM policy, index template, Kibana data view & saved searches

- **Goal:** Idempotent setup Job/script creates: ILM policy `hoprelay-logs-policy` (hot 7d → warm 30d → delete 90d), index template `hoprelay-logs-template` matching `hoprelay-logs-*` with explicit mappings (`@timestamp` date, keyword fields level/service/request_id/task_id/short_code/logger/kubernetes fields, text message/exc_info) and ILM policy attached, Kibana data view `hoprelay-logs-*` and saved searches for: request_id trace, error rate, redirect latency, worker task failures.
- **Prerequisites:** `6.3` complete.
- **Primary artifacts:** `deploy/k8s/logging/elastic-setup-job.yaml` (pinned image e.g. `curlimages/curl` explicit version, ServiceAccount, waits for ES/Kibana health, performs idempotent PUTs via APIs, non-sensitive), `deploy/k8s/logging/kibana-saved-objects.ndjson` (saved searches/data view referenced/imported by job or script), `scripts/dev-up.sh` updated to apply after Fluent Bit, `docs/evidence/6.4-ilm-kibana.md`.
- **Verification:**
  ```bash
  kubectl -n hoprelay delete job elastic-setup --ignore-not-found
  kubectl apply -f deploy/k8s/logging/elastic-setup-job.yaml
  kubectl -n hoprelay wait --for=condition=complete job/elastic-setup --timeout=240s
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/elasticsearch 19200:9200 >/tmp/es-pf.log 2>&1 & ES_PID=$!
  kubectl -n hoprelay port-forward --address 127.0.0.1 svc/kibana 15601:5601 >/tmp/kibana-pf.log 2>&1 & KB_PID=$!
  trap 'kill $ES_PID $KB_PID 2>/dev/null || true' EXIT
  curl -fsS http://127.0.0.1:19200/_ilm/policy/hoprelay-logs-policy | grep -q '"hot"'
  curl -fsS http://127.0.0.1:19200/_ilm/policy/hoprelay-logs-policy | grep -q '"delete"'
  curl -fsS http://127.0.0.1:19200/_index_template/hoprelay-logs-template | grep -q 'hoprelay-logs'
  curl -fsS -H 'kbn-xsrf: true' 'http://127.0.0.1:15601/api/data_views' | grep -q 'hoprelay-logs'
  curl -fsS -H 'kbn-xsrf: true' 'http://127.0.0.1:15601/api/saved_objects/_find?type=search&per_page=50' | grep -q 'request_id'
  kill $ES_PID $KB_PID
  ```
- **Failure / rollback check:** Job non-zero → inspect `kubectl -n hoprelay logs job/elastic-setup`; ES API version syntax differences → fix idempotent payloads; Kibana saved object import conflicts → delete/recreate namespace-local objects via API. Rollback: delete Job; policies/templates can be deleted via ES API (dev only) and reapplied.
- **Doc updates:** `docs/evidence/6.4-ilm-kibana.md`, `docs/RUNBOOK.md` §Observability queries (real Kibana/ES queries), `CHANGELOG.md`.

### [ ] 6.5 End-to-end log correlation & ES-outage isolation verification

- **Goal:** Prove Flow correlation and resilience: one redirect through ingress yields API + worker log documents in ES sharing the request_id captured from response header; `service` distinguishes `api`/`worker`/`beat`; redaction spot-check (no tokens/passwords/raw IPs/presigned signatures); scaling ES to 0 / stopping it does not break redirects (stdout-only, `api`/`worker` remain healthy); restoring ES resumes shipping.
- **Prerequisites:** `6.4` complete.
- **Primary artifacts:** `scripts/verify-log-pipeline.sh` (creates link/redirect via ingress, captures `X-Request-ID`, polls ES `_search` for both `service:api` and `service:worker` docs sharing `request_id` within timeout, asserts required fields and `service` values, scans `_source` strings for sentinel/secret patterns + IPv4 regex excluding no fields after pod_ip removal (allow version-like strings carefully — script uses strict tokens), scales `statefulset/elasticsearch` to 0, waits pods gone, performs redirect expecting 302, checks API `/healthz` 200, restores replicas 1, waits ready, re-runs log check), `docs/evidence/6.5-log-pipeline.md`.
- **Verification:**
  ```bash
  bash scripts/verify-log-pipeline.sh
  test -s docs/evidence/6.5-log-pipeline.md
  ```
- **Failure / rollback check:** Missing worker log with same request_id → verify Celery header propagation/hooks and Fluent Bit parsing; any leaked secret/IP → fix app/fluent-bit config and rerun; ES down impacting redirects → fix app (must not call ES). Rollback: scale ES back to 1; no app changes needed.
- **Doc updates:** `docs/evidence/6.5-log-pipeline.md`, `docs/RUNBOOK.md` observability troubleshooting, `CHANGELOG.md`.

### [ ] 6.6 Phase 6 gate & evidence

- **Goal:** Demonstrate M5 acceptance on a fresh kind deployment via `dev-up.sh` including logging; update runbook/scripts; capture gate evidence.
- **Prerequisites:** `6.1`–`6.5` complete.
- **Primary artifacts:** updated `scripts/dev-up.sh` (full order: cluster → base → backing → ES/Kibana? order: base → backing → image/load → migrate → app → ingress → observability/logging → setup job), `docs/RUNBOOK.md` observability section finalized for v1, `docs/evidence/6.6-phase-6-gate.md` (fresh-cluster deploy log + verify-log-pipeline output + saved search list).
- **Verification:**
  ```bash
  bash scripts/dev-down.sh
  kind delete cluster --name hoprelay 2>/dev/null || true
  bash scripts/dev-up.sh
  bash scripts/verify-log-pipeline.sh
  test -s docs/evidence/6.6-phase-6-gate.md
  kubectl -n hoprelay get pods
  ```
- **Failure / rollback check:** Fresh bring-up must succeed without manual interventions; if `dev-up.sh` misses logging steps/order, fix script and rerun from clean cluster. Rollback: delete cluster; no user data exists in dev.
- **Doc updates:** `docs/evidence/6.6-phase-6-gate.md`, `docs/RUNBOOK.md`, `CHANGELOG.md`, this file checkboxes `6.1`–`6.6`.

---

## Phase 7 — Hardening, Resilience, Load & Release Readiness (handoff M7)

### [ ] 7.1 Integration test suite & CI integration job

- **Goal:** Automated integration suite covering full flow create→redirect→rollup→stats→export against compose backing services, runnable locally and in CI; mark `@pytest.mark.integration`.
- **Prerequisites:** `6.6` complete.
- **Primary artifacts:** `tests/test_integration.py` (happy path incl. click_events row, rollup trigger, stats == count, export success + CSV presigned download; isolation/cleanup per test; deterministic waits/polling with timeouts, no fixed sleeps where avoidable), `pyproject.toml` pytest markers config, `Makefile` target `test-integration` (brings up compose services if needed, runs `uv run pytest -q -m integration`, tears down), `.github/workflows/ci.yml` added `integration` job (GitHub Actions services or `docker compose` bring-up), `docs/evidence/7.1-integration.md`.
- **Verification:**
  ```bash
  make dev-down && make dev-up && make migrate
  make test-integration
  make lint typecheck test
  grep -q 'integration' .github/workflows/ci.yml
  test -s docs/evidence/7.1-integration.md
  ```
- **Failure / rollback check:** Flaky timing → replace sleeps with poll/timeouts; CI-only failure → inspect job logs and fix environment parity; never mark integration tests `skip`/`xfail` to pass. Rollback: revert test/CI additions.
- **Doc updates:** `docs/evidence/7.1-integration.md`, `CHANGELOG.md`.

### [ ] 7.2 Failure-injection drills & automated resilience tests

- **Goal:** Prove handoff §18/§19 failure semantics on compose + kind: Redis down → redirect still 302 via Postgres fallback (cache miss), rate limit fail-open, enqueue error logged with request_id/short_code; `/readyz` 503 while `/healthz` 200, recovers automatically when Redis returns; Postgres down → `/readyz` 503/readiness fails (kind removes endpoint), `/healthz` 200; recovery when back; ES outage isolation already proven in 6.5 (re-check documented).
- **Prerequisites:** `7.1` complete.
- **Primary artifacts:** `tests/test_resilience.py` (unit-level fail-open/miss/enqueue error tests if not already covered; keep deterministic), `scripts/failure-drills.sh` (compose drill: ensure stack up/migrated + link/cache warm; `dc stop redis`; assert redirect 302, `link:{code}` cache miss path hit DB fallback, anon redirect not blocked by rate limiter, API log contains enqueue error with same request_id, `/readyz` 503, `/healthz` 200; `dc start redis`; wait ready 200; create/warm another link; `dc stop postgres`; assert `/readyz` 503 `/healthz` 200, redirect behavior documented (cannot serve miss; cache hit may still 302? measure and record actual degraded behavior per architecture, do not assume); `dc start postgres`; wait ready; verify full flow works again; restore stack), `docs/evidence/7.2-failure-drills.md` (timestamps, responses, log excerpts without secrets).
- **Verification:**
  ```bash
  make dev-up && make migrate
  bash scripts/failure-drills.sh
  uv run pytest -q tests/test_resilience.py
  test -s docs/evidence/7.2-failure-drills.md
  ```
- **Failure / rollback check:** Any unexpected 5xx/blocking timeout during Redis/Postgres outage → fix timeout/fail-open logic and regression tests; never edit script to skip assertions. Ensure stack restored before exit (`trap`), otherwise `make dev-down && make dev-up`. Rollback: `make dev-down && make dev-up`.
- **Doc updates:** `docs/evidence/7.2-failure-drills.md`, `docs/RUNBOOK.md` failure playbooks (real diagnostics/recovery), `CHANGELOG.md`.

### [ ] 7.3 Statelessness & chaos drills on kind (handoff §9, M6 deferred checks)

- **Goal:** Demonstrate statelessness checklist fully and chaos behaviors with observability active: API pod kill mid-load → no 502s/connection failures, no lost clicks for acknowledged redirects, new pod Ready; rolling update image `hoprelay:rollout-test` → zero failed requests; Beat replicas stay 1 across rollout and rollup lock holds; scale worker 3 and back; duplicate `record_click` and concurrent rollups idempotent (pytest + live task replay); all §9 checklist items checked with evidence.
- **Prerequisites:** `7.2` complete; kind cluster deployed by `scripts/dev-up.sh` with logging.
- **Primary artifacts:** `loadtest/drill-load.js` (k6 steady redirect load against `hoprelay.local` with low error threshold 0%, disabled thresholds? use `http_req_failed: ['rate==0']` plus graceful handling of in-flight aborted requests? No 502 allowed; k6 may see connection resets if endpoint removal too slow — that is a failure to fix per acceptance; script asserts), `scripts/statelessness-drills.sh` (builds `hoprelay:local` and `hoprelay:rollout-test` via `docker build` + kind load; runs k6 load in background/low rps via `k6 run`; deletes one api pod `kubectl delete pod -l app=api --wait=false` one at a time; waits rollout; asserts k6 exit 0 & no 5xx; captures DB click count vs redirected count approximation? exact click count check via duplicate-free click_ids: count increases ≥ redirects before kill window documented; rolling update `kubectl set image deploy/api api=hoprelay:rollout-test`, wait rollout, assert k6 ok, revert image to `hoprelay:local`; checks beat replicas==1 before/after; `kubectl scale deploy/worker --replicas=3`, wait, back to 1; runs `uv run pytest -q tests/test_tasks.py tests/test_rollups.py`; scans §9 checklist into table? Evidence doc manually records 13 items with proof commands), `docs/evidence/7.3-statelessness-evidence.md` (every §9 bullet with status PASS + evidence reference; pod kill/rolling update logs/timings).
- **Verification:**
  ```bash
  bash scripts/statelessness-drills.sh
  test -s docs/evidence/7.3-statelessness-evidence.md
  grep -c '^| §9' docs/evidence/7.3-statelessness-evidence.md | grep -qx 13
  test "$(kubectl -n hoprelay get deploy beat -o jsonpath='{.spec.replicas}')" = "1"
  kubectl -n hoprelay get pods
  ```
  (Evidence table uses 13 rows prefixed `| §9` matching the checklist items; adjust exact grep to match documented template in evidence file.)
- **Failure / rollback check:** Any 502/timeouts → inspect `preStop` timing, readiness probe, terminationGracePeriod, ingress propagation (R7); fix manifests/args, rerun. Lost clicks without recorded error → worker ack/retry bug; must fix. Never lower k6 assertions to pass; if host resource limits cause failures, record and fix config/limits. Rollback: `./scripts/dev-up.sh` restores baseline images/manifests.
- **Doc updates:** `docs/evidence/7.3-statelessness-evidence.md`, `docs/RUNBOOK.md` graceful shutdown/rollback section, `CHANGELOG.md`.

### [ ] 7.4 Security hardening pass & audit

- **Goal:** Prove NFR-6/NFR-8 and handoff §18.8: containers non-root, read-only root FS, no secrets in image/git/logs, `pip-audit` clean, path/rate-limit protections verified, NetworkPolicies block unexpected egress/ingress, trust boundary for client IP spoofing holds, image size < 250 MB, presigned URLs not logged.
- **Prerequisites:** `7.3` complete.
- **Primary artifacts:** `scripts/security-audit.sh` (runs: `uv run pip-audit` must exit 0 or documented zero-vuln; `docker run --rm --entrypoint id hoprelay:local` asserts uid≠0; image size < 250 MB; `git ls-files | grep -E '^\\.env$|secret\\.ya?ml$'` ensure no real secrets tracked, `secret.example.yaml` only placeholders; `git grep -nE` sentinel leak check in logs/evidence; Kubernetes securityContext checks via kubectl jsonpath for api/worker/beat/migrate; runtime egress denial test: create temporary pod in namespace hoprelay labeled `app=api` image pinned curlimages/curl running `curl --max-time 5 -sS http://elasticsearch:9200` must fail (policy blocks API→ES), and temp pod in default namespace reaching `postgres.hoprelay.svc:5432` must fail; rate limit live check via ingress 11th anon create → 429; X-Forwarded-For spoof test: requests with forged XFF from outside ingress namespace cannot bypass per-IP limit — orchestrator test via compose/direct API with trusted proxy config or documented kind test; clean up temp pods with trap; checks no public exposure of ES/Kibana services (ClusterIP only, dev-only comment present)), `docs/evidence/7.4-security-audit.md`.
- **Verification:**
  ```bash
  bash scripts/security-audit.sh
  test -s docs/evidence/7.4-security-audit.md
  ```
- **Failure / rollback check:** Vulnerability in dependency → update pinned version + lockfile, rerun tests/audit; if no fix available, document accepted risk with ADR (only option) rather than silently ignoring; NetworkPolicy gap → fix policy manifests; secret leak → rotate dev secret + purge evidence/doc. Rollback: revert manifest/script changes; rotate credentials if leaked.
- **Doc updates:** `docs/evidence/7.4-security-audit.md`, `docs/RUNBOOK.md` §Security operations, `CHANGELOG.md`.

### [ ] 7.5 Load test: k6 1,000 RPS redirect for 5 minutes

- **Goal:** Measure NFR-3 latency under load on kind: cache-hit redirect scenario 1,000 RPS for 5 min meets `p99 < 50 ms`, errors 0; Postgres-miss path scenario meets `p99 < 150 ms`; record p50/p95/p99, RPS, error rate, host resources, Beat/worker behavior. Load override of redirect rate limit documented/restored (ADR-0011).
- **Prerequisites:** `7.4` complete; k6 binary pinned installed in WSL2 (install during step, record version).
- **Primary artifacts:** `loadtest/redirect.js` (constant-arrival-rate 1000 RPS for 5m against pre-created code via `http://hoprelay.local` with `Host` header/--resolve equivalent via k6 options/hosts? k6 uses `--resolve` CLI flags; script takes `CODE` env; thresholds: `http_req_failed rate==0`, `http_req_duration p(99)<50`; checks status 302 and Location), `loadtest/redirect-miss.js` (unique unknown 7-char codes each iteration against ingress → 404 Postgres miss path; thresholds `http_req_failed rate==0` treating 404 as expected `http_req_duration p(99)<150`), `scripts/loadtest.sh` (deploy kind stack or assume running; create link, warm `link:{code}` via redirect; temporarily patch API ConfigMap/env `RATE_LIMIT_REDIRECT_PER_IP=1000000` and rollout restart, record override; run both k6 scenarios with `--summary-export docs/evidence/7.5-k6-summary.json` (and miss summary), assert exit 0 thresholds; restore default configmap value + rollout restart; record `kubectl top nodes/pods` during/after in evidence), `docs/evidence/7.5-k6-results.md`.
- **Verification:**
  ```bash
  command -v k6 >/dev/null
  bash scripts/loadtest.sh
  test -s docs/evidence/7.5-k6-results.md
  test -s docs/evidence/7.5-k6-summary.json
  grep -q '"http_req_duration"' docs/evidence/7.5-k6-summary.json
  test "$(kubectl -n hoprelay get configmap hoprelay-config -o jsonpath='{.data.RATE_LIMIT_REDIRECT_PER_IP}')" = "6000/min"
  ```
- **Failure / rollback check:** Threshold failure → profile hot path (Redis pipeline, uvicorn workers, event loop blocking, Celery publish settings, rate limiter calls), optimize and rerun; **never relax NFR-3 thresholds**. If hardware-bound 8 GB host can't reach target after optimization, record as release blocker/risk (do not fake pass; escalate ADR). Ensure rate-limit config restored. Rollback: restore ConfigMap/rollout; stop background load.
- **Doc updates:** `docs/evidence/7.5-k6-results.md`, `README.md` performance notes/known limitations after final doc pass, `CHANGELOG.md`.

### [ ] 7.6 CI finalization & documentation completion

- **Goal:** Release-grade docs and CI: README quickstart becomes real (not placeholder), architecture/runbook/known limitations (`visibility_timeout`, idempotency guarantees, GeoIP skipped, dev-only ES security, 8 GB host profile), OpenAPI docs verified, CI green end-to-end (lint, typecheck, unit, integration, image build, pip-audit, coverage), clone→kind under 30 min timed.
- **Prerequisites:** `7.5` complete.
- **Primary artifacts:** `.github/workflows/ci.yml` final (all jobs, coverage gate, integration job, `pip-audit`, no push by default), `scripts/verify-docs-links.sh` (checks relative Markdown links in README/ROADMAP/docs/AGENTS/CHANGELOG resolve to existing files/anchors where feasible), `README.md` finalized (remove "not executable yet" only for commands that now work; document actual usage, architecture, limitations, `visibility_timeout`, idempotency, dev credentials setup, evidence links), `docs/RUNBOOK.md` completed (no unresolved TBD placeholders for v1 flows), `docs/ARCHITECTURE.md` synced with final implementation, `docs/evidence/7.6-release-readiness.md` (timed clean clone→`dev-up.sh`→smoke <30 min; CI run URLs; docs link check output).
- **Verification:**
  ```bash
  bash scripts/verify-docs-links.sh
  ! grep -RInE 'TBD|PLACEHOLDER' README.md docs/RUNBOOK.md | grep -v 'placeholder-only' | grep -q .
  ! grep -RInE 'image:.*:latest|FROM .*:latest' deploy/ .github/ Dockerfile 2>/dev/null | grep -q .
  make lint typecheck test test-integration
  uv run pip-audit
  test -s docs/evidence/7.6-release-readiness.md
  ```
- **Failure / rollback check:** Broken links/TBDs → fix docs; CI red → fix root cause, never remove required jobs; timed bring-up > 30 min → optimize scripts/docs and identify slow steps, record actual timing. Rollback: revert docs/CI changes.
- **Doc updates:** `README.md`, `docs/RUNBOOK.md`, `docs/ARCHITECTURE.md`, `docs/evidence/7.6-release-readiness.md`, `CHANGELOG.md`.

### [ ] 7.7 Final acceptance audit, execution report & release tag

- **Goal:** Audit handoff §18 system acceptance criteria (9 items) and §22 Definition of Done against evidence, produce execution report, run final acceptance script on fresh kind deployment, tag `v1.0.0` locally (push only when remote publication is authorized).
- **Prerequisites:** `7.6` complete.
- **Primary artifacts:** `scripts/verify-acceptance.sh` (fresh-ish verification orchestrator: checks all gate evidence files exist/non-empty; checks every non-stretch step in this plan is `[x]`; runs `make lint typecheck test test-integration`; runs or verifies latest kind deployment via `dev-up.sh` + `smoke-kind.sh` + `verify-log-pipeline.sh`; runs `bash scripts/security-audit.sh`; asserts git tag `v1.0.0` exists at HEAD when run with `--final`), `docs/evidence/7.7-final-acceptance.md` (table mapping handoff §18 criteria 1–9 → evidence files/commands/results; §9 checklist link; §22 DoD checklist), `docs/evidence/7.7-execution-report.md` (built summary, deviations from handoff with ADR refs, open questions resolved Q1–Q12, remaining risks/limitations, CI links), annotated git tag `v1.0.0` after green run.
- **Verification:**
  ```bash
  bash scripts/verify-acceptance.sh
  test -s docs/evidence/7.7-final-acceptance.md
  test -s docs/evidence/7.7-execution-report.md
  git tag --list 'v1.0.0' | grep -qx 'v1.0.0'
  test "$(grep -c '^### \[ \]' docs/EXECUTION_PLAN.md)" = "0"
  ```
- **Failure / rollback check:** Any missing/red acceptance item blocks tagging; reopen the owning step, record gap, fix and re-run. If tagging was premature, delete local tag `git tag -d v1.0.0` and recreate only after green. Push commit/tag only per user instruction (remote repo `origin` already configured).
- **Doc updates:** `docs/evidence/7.7-final-acceptance.md`, `docs/evidence/7.7-execution-report.md`, `CHANGELOG.md` (release date/1.0.0 entry), this file all remaining checkboxes.

---

## Stretch Workstreams (non-blocking — not required for v1 Definition of Done)

> Stretch items are **not** phases, have no checkboxes in the v1 gate count, and must not block any phase gate. Execute only on explicit request after `7.7` (unless noted). All guardrails in `AGENTS.md` still apply (no `:latest`, evidence, ADR for deviations). Each item still follows the same six-field format so a future daily prompt can run it standalone.

### ST.1 KEDA worker autoscaling on Redis queue depth (handoff S14, P2)

- **Goal:** Add KEDA `ScaledObject` targeting worker Deployment on Redis list length (`celery` queue) with min/max replicas, replacing/augmenting CPU HPA fallback.
- **Prerequisites:** `7.7` complete; KEDA installed with pinned version.
- **Primary artifacts:** `deploy/k8s/worker/keda-scaledobject.yaml`, `deploy/k8s/worker/README.md` (HPA vs KEDA handoff), ADR recording trigger/auth ref.
- **Verification:** `kubectl apply -f deploy/k8s/worker/keda-scaledobject.yaml && kubectl -n hoprelay get scaledobject worker-scaledobject -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' | grep -qx True`; enqueue backlog and observe `kubectl -n hoprelay get hpa keda-hpa-worker` scale-up; record evidence.
- **Failure / rollback:** KEDA unavailable/CRD mismatch → delete ScaledObject and restore CPU HPA (`kubectl apply -f deploy/k8s/worker/hpa.yaml`); record why.
- **Doc updates:** `docs/evidence/ST.1-keda.md`, `docs/RUNBOOK.md` scaling section, `CHANGELOG.md`.

### ST.2 Argo CD GitOps

- **Goal:** Manage `deploy/k8s/` via Argo CD Applications (Kustomize overlays dev/prod-shaped), migrate Job as sync hook/ordered wave.
- **Prerequisites:** `7.7` complete; Argo CD installed pinned in kind.
- **Primary artifacts:** `deploy/gitops/argocd/` app manifests, Kustomize overlays, ADR superseding ADR-0002 apply-script mode (scripts remain fallback).
- **Verification:** `kubectl -n argocd get applications` shows Synced/Healthy; change git image tag → auto-sync rollout with zero downtime; evidence file.
- **Failure / rollback:** App OutOfSync/Degraded → revert commit or set sync policy manual; fall back to `scripts/dev-up.sh`; never bypass with manual cluster edits.
- **Doc updates:** `docs/evidence/ST.2-argocd.md`, `docs/ARCHITECTURE.md`, `docs/RUNBOOK.md`, `CHANGELOG.md`.

### ST.3 External Secrets Operator / Vault

- **Goal:** Replace dev Secret generator with ExternalSecret/Vault-backed secret delivery for non-dev environments.
- **Prerequisites:** `7.7` complete; ESO/Vault pinned; ADR for secret store.
- **Primary artifacts:** `deploy/k8s/base/externalsecret.yaml`, ESO install script, ADR superseding parts of ADR-0014.
- **Verification:** Secret synced from store; pods consume without committed values; `kubectl get externalsecret` SecretSynced True; no values in logs; evidence.
- **Failure / rollback:** Store unavailable → revert to dev secret generator (`scripts/k8s-secrets-dev.sh`), delete ExternalSecret; document.
- **Doc updates:** `docs/evidence/ST.3-external-secrets.md`, `docs/RUNBOOK.md`, `CHANGELOG.md`.

### ST.4 Service mesh (mTLS, telemetry)

- **Goal:** Optional mesh (e.g., pinned Linkerd/Istio) providing mTLS between workloads and golden metrics.
- **Prerequisites:** `7.7` complete; observability stack in place; explicit request.
- **Primary artifacts:** mesh install/base config, namespace injection/authorization policies, resource impact note for 8 GB host.
- **Verification:** workloads meshed (`linkerd check`/`istioctl analyze` as applicable), redirect smoke green, zero errors; evidence.
- **Failure / rollback:** Resource pressure/breakage → remove injection and uninstall mesh; manifests remain mesh-agnostic.
- **Doc updates:** `docs/evidence/ST.4-mesh.md`, `docs/ARCHITECTURE.md`, `CHANGELOG.md`.

### ST.5 Prometheus metrics & Grafana dashboards/alerts

- **Goal:** Add `/metrics` (pinned client), ServiceMonitor/scrape config, dashboards for redirect latency, cache hit ratio, queue depth, worker failures, alerts.
- **Prerequisites:** `7.7` complete; Prometheus/Grafana pinned install.
- **Primary artifacts:** metrics endpoint + tests, `deploy/k8s/monitoring/` manifests/dashboards, alert rules, ADR.
- **Verification:** `promtool check rules`/Grafana provisioning APIs + live redirect increments counters; evidence.
- **Failure / rollback:** Monitoring down must not affect app (scrape failure isolation); remove manifests to rollback.
- **Doc updates:** `docs/evidence/ST.5-metrics.md`, `docs/RUNBOOK.md`, `CHANGELOG.md`.

### ST.6 ECK operator / managed-cloud production overlays (Terraform)

- **Goal:** Production-target packaging: ECK operator for ES/Kibana and/or Terraform modules for managed Postgres/Redis/S3/Elastic Cloud plus secret-less workload env wiring.
- **Prerequisites:** `7.7` complete; chosen cloud account/budget approved (new ADR supersedes ADR-0005/0007).
- **Primary artifacts:** `deploy/terraform/` modules + environment examples, ECK manifests/values, cloud ADR, cost note.
- **Verification:** `terraform fmt -check -recursive && terraform validate`; plan/apply in approved non-prod account (recorded); kind tests unaffected; evidence.
- **Failure / rollback:** `terraform destroy` for non-prod resources; keep v1 kind flow independent.
- **Doc updates:** `docs/evidence/ST.6-cloud-overlays.md`, `docs/ARCHITECTURE.md`, `CHANGELOG.md`.

### ST.7 Multi-cluster / multi-region

- **Goal:** Active-passive or active-active multi-cluster design (externalized state/global DNS/DB replication).
- **Prerequisites:** ST.6 complete or explicit architecture engagement.
- **Primary artifacts:** design ADR + manifests/infra, failover runbook.
- **Verification:** documented failover drill in non-prod with measured RTO/RPO and evidence.
- **Failure / rollback:** Fail back to primary; feature is design-only until resources approved.
- **Doc updates:** `docs/evidence/ST.7-multicluster.md`, `docs/ARCHITECTURE.md`, `CHANGELOG.md`.

### ST.8 v2 product features (custom aliases, QR, GeoIP MaxMind, real-time dashboards)

- **Goal:** Deliver product backlog beyond v1 scope with individual ADRs/specs.
- **Prerequisites:** `7.7` complete; product owner prioritization.
- **Primary artifacts:** feature specs/endpoints/migrations per feature (custom alias validation + uniqueness; QR service optional; MaxMind GeoLite2 lookup in worker only, never redirect path; websocket/SSE dashboards).
- **Verification:** feature-specific tests + API contract updates + regression suite green; evidence.
- **Failure / rollback:** schema migrations reversible; feature flags/ADR decide rollback; no impact on v1 non-goals unless explicitly approved.
- **Doc updates:** ADRs, `README.md`, `CHANGELOG.md`, evidence.

### ST.9 RS256 JWT for external verification

- **Goal:** Dual-key RS256 signing with JWKS endpoint + key rotation procedure (Q3 alternative).
- **Prerequisites:** `7.7` complete; explicit requirement for external verifiers.
- **Primary artifacts:** JWT config/code/tests, key management ADR (Secret references), JWKS endpoint.
- **Verification:** token signed RS256 verifies via JWKS; rotation test keeps old key valid until access TTL; full auth suite green; evidence.
- **Failure / rollback:** Revert to HS256 via config flag; invalidate sessions by rotating keys/secrets.
- **Doc updates:** `docs/evidence/ST.9-rs256.md`, `docs/RUNBOOK.md` key rotation, `CHANGELOG.md`.

### ST.10 Helm chart packaging

- **Goal:** Package `deploy/k8s` workloads as a parameterized Helm chart with values for image tags/replicas/resources.
- **Prerequisites:** `7.7` complete.
- **Primary artifacts:** `deploy/helm/hoprelay/` chart, lint/template CI job, parity test vs raw manifests.
- **Verification:** `helm lint deploy/helm/hoprelay` and `helm template ... | kubeconform -strict` (pinned tool) pass; rendered smoke deploy on kind; evidence.
- **Failure / rollback:** Keep raw manifests as source of truth until parity proven; drop chart if drift cannot be maintained.
- **Doc updates:** `docs/evidence/ST.10-helm.md`, `README.md`, `CHANGELOG.md`.

---

## Traceability — handoff scope, FRs/NFRs, risks → steps

### Scope items (handoff §3)

| ID | Feature | Steps |
|---|---|---|
| S1 | User registration/login/refresh/logout | `2.3` |
| S2 | Create short link (auth + anonymous) | `2.4` |
| S3 | Redirect `GET /{code}` with Redis cache-aside | `2.5`, `3.3` |
| S4 | Async click event ingestion (Celery) | `3.1`, `3.2`, `3.3` |
| S5 | Link metadata CRUD (list/get/deactivate/expiry) | `2.4` |
| S6 | Per-link analytics endpoint (cached) | `4.1` |
| S7 | Daily rollup job (Celery Beat) | `4.2`, `4.3` |
| S8 | CSV export to MinIO + presigned URL | `4.4`, `4.5` |
| S9 | Rate limiting create + redirect | `2.6` |
| S10 | JSON logging + Fluent Bit → ES → Kibana | `2.2`, `3.1`, `6.1`–`6.6` |
| S11 | Health/readiness/liveness/startup endpoints | `1.4`, `2.2`, `5.5` |
| S12 | Graceful shutdown on SIGTERM | `1.5`, `5.5`, `7.3` |
| S13 | Migrations as Kubernetes Job | `2.1`, `5.4` |
| S14 | KEDA scaling on queue depth (P2) | **Stretch `ST.1`** (fallback worker HPA in `5.6`) |

### Functional / non-functional requirements

| ID | Covered by steps |
|---|---|
| FR-1 Auth | `2.3` |
| FR-2 Link creation | `2.4`, `2.6`, `3.3` |
| FR-3 Redirect | `2.5`, `2.6`, `3.3` |
| FR-4 Click ingestion | `3.1`, `3.2`, `3.3` |
| FR-5 Analytics | `4.1` |
| FR-6 Rollup job | `4.2`, `4.3` |
| FR-7 CSV export | `4.4`, `4.5` |
| FR-8 Rate limiting | `2.6` |
| NFR-1 Statelessness | `5.5`, `5.6`, `7.3` (+ handoff §9 evidence) |
| NFR-2 Availability (replicas/PDB/rollout) | `5.5`, `7.3` |
| NFR-3 Latency | `3.4` (click smoke), `7.5` (NFR-3 thresholds) |
| NFR-4 Durability / idempotency | `3.2`, `4.2`, `7.2`, `7.3` |
| NFR-5 Observability | `2.2`, `3.1`, `6.1`–`6.5` |
| NFR-6 Security | `1.5`, `5.2`–`5.7`, `7.4` |
| NFR-7 Lifecycle / graceful shutdown | `5.5`, `5.6`, `7.3` |
| NFR-8 Image hygiene | `1.5`, `7.4` |

### Handoff tasks (§17) and open questions (§20)

- M0 → Phase 1 (`1.1`–`1.9`); M1 → Phase 2 (`2.1`–`2.7`); M2 → Phase 3 (`3.1`–`3.4`); M3 → `4.1`–`4.3`; M4 → `4.4`–`4.6`; M5 → Phase 6 (`6.1`–`6.6`); M6 → Phase 5 (`5.1`–`5.9`, chaos in `7.3`); M7 → Phase 7 (`7.1`–`7.7`).
- Q1–Q12 → locked defaults in ADR-0009 (plus ADR-0001/0013/0015 where related).
- Risks R1–R17 → mitigations mapped in `ROADMAP.md` §5; failure drills in `7.2`/`7.3`.

### Handoff §9 Statelessness checklist → evidence location

Evidence file `docs/evidence/7.3-statelessness-evidence.md` must contain a 13-row table (one row per handoff §9 checkbox, each row prefixed `| §9`) with PASS + proof command/output reference for: no session memory; no local-disk source of truth; no background threads/in-process schedulers; Beat single replica; no SQLite/local cache; config via env; migrations Job not startup; logs stdout/stderr only; readiness fails DB/Redis down while liveness is process-only; SIGTERM drain; `preStop` sleep 5 s; one image three commands; pods no PVC/StatefulSet identity.
