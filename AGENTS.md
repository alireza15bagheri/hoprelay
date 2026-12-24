# AGENTS.md — AI Coding Guardrails

**Project:** HopRelay (repo `hoprelay`) · **Status:** planning baseline
**Audience:** every AI coding agent or human executing a step from [`docs/EXECUTION_PLAN.md`](docs/EXECUTION_PLAN.md). These rules are binding unless the user explicitly overrides them in writing.

---

## 1. Daily step protocol

When invoked with **`Execute step <STEP_ID> from docs/EXECUTION_PLAN.md`**:

1. **Read first:** the step section, its listed prerequisites, referenced ADRs in [`docs/DECISIONS.md`](docs/DECISIONS.md), relevant handoff sections (`E:\projects\HopRelay.md`), and affected docs. Do not rely on memory of earlier runs.
2. **Verify prerequisites:** check the earlier steps are checked `[x]` and required services/tools are running. If not, stop and report — never skip ahead.
3. **Scope discipline:** implement only the step's primary artifacts plus required doc updates. Do not implement future steps, refactor unrelated code, rename contract paths/env vars, or add unrequested features.
4. **Plan minimally:** keep diffs focused; follow existing naming/structure/patterns; preserve workload behavior unless the step explicitly changes it.
5. **Implement + test:** add/adjust tests in the same step; never use `skip`/`xfail`/reduced thresholds to get green.
6. **Run exact verification commands** from the step, from repo root, in the canonical WSL2 Ubuntu bash environment (`set -euo pipefail`). Capture summarized output for evidence.
7. **Evidence + docs:** write/update the listed evidence file and docs (including `CHANGELOG.md`, `EXECUTION_PLAN.md` checkboxes, `DECISIONS.md` for any deviation). Never include secrets, tokens, credentials, presigned URLs, or raw client IPs in evidence or logs.
8. **Stop on red:** if verification fails, do not mark the step `[x]`; apply the step's failure/rollback check, record the blocker, and report. A step is complete only when artifacts exist, verification exits 0, evidence exists, doc updates are applied, and the checkbox is `[x]`.
9. **Commit/push:** commit only coherent step changes (no secrets); push only when the user asks or a step explicitly authorizes publication. Never force-push `main`.

If a requirement is ambiguous or conflicts with handoff/ADRs: **stop and ask**, referencing the Open Question ID or handoff section; do not invent product behavior.

---

## 2. Non-negotiable architecture invariants

- **Stateless app tier (handoff C1):** API, Celery worker, and Beat hold zero authoritative state. No PVCs/StatefulSet identity, no session/request state in memory across requests, no background threads/`asyncio.create_task`/in-process schedulers, no SQLite/local file DB/cache, no exports stored only on pod disk. State lives only in PostgreSQL, Redis, MinIO, Elasticsearch (log sink).
- **Mandated stack (C2/C3/C4/C5):** PostgreSQL, Redis, MinIO, Celery, Elasticsearch/Kibana, Fluent Bit via Kubernetes; Docker image is the deployment unit; Kubernetes orchestrates; **one image** runs API/worker/Beat by different `command`; app logs go to stdout/stderr only and **never call Elasticsearch directly**.
- **Redirect hot path:** no synchronous Postgres writes; Redis cache-aside with Postgres-miss fallback; enqueue click asynchronously; broker/cache/rate-limit failures degrade gracefully and still return 302 with structured error log (ADR-0011).
- **Idempotency:** `record_click` uses `ON CONFLICT (click_id) DO NOTHING`; rollups use advisory try-lock + affected-day recompute (ADR-0010); exports write deterministic keys. Preserve these semantics.
- **Celery config:** `task_acks_late=True`, `worker_prefetch_multiplier=1`, `task_reject_on_worker_lost=True`, JSON only, UTC, `visibility_timeout=3600` (documented risk). Do not change without ADR.
- **Beat singleton:** Deployment `replicas: 1`, `strategy: Recreate`; advisory lock remains defense-in-depth.
- **Migrations:** Alembic via Kubernetes `Job` before API rollout; **never** run migrations at pod startup. Local `make migrate` only for dev.
- **Config/secrets:** env/ConfigMap/Secret only; nothing environment-specific baked in image; no secret values in git/images/logs/evidence/templates. `.env` is local-only/gitignored; `.env.example` names/placeholders only.
- **Privacy/redaction:** never log passwords, JWTs/refresh tokens, authorization headers, raw IPs, presigned URL query strings/signatures; `ip_hash = sha256(ip + IP_HASH_SALT)` computed before enqueue; `country` nullable (GeoIP skipped v1).
- **UTC everywhere** for timestamps and rollup day boundaries (Q12).
- **Base62 codes:** 7-char generated codes, collision-checked ≤ 5 retries; custom aliases are out of v1 scope.

---

## 3. Versioning & dependency hygiene

- **No `latest` tags anywhere** — Dockerfiles, compose, Kubernetes manifests, CI, scripts, docs examples. Pin explicit version tags or digests (e.g., `python:3.12-slim-bookworm@sha256:...`, `postgres:16.x`, `redis:7.x`, pinned MinIO/ES/Kibana/Fluent Bit/ingress-nginx/kind/metrics-server/k6 versions). Local app image tag is `hoprelay:local` (or `hoprelay:<variant>`), never `hoprelay:latest`.
- **Python:** 3.12 only (`.python-version`); declare dependencies in `pyproject.toml` dependency groups, commit `uv.lock`, install with `uv sync --frozen`, run via `uv run ...`. New dependency requires justification in the step evidence (or ADR if architecture-affecting) and must be pinned through the lockfile; do not add a second package manager.
- **No silent upgrades:** version bumps are deliberate changes with lock refresh + full verification.

---

## 4. Cross-platform command policy

- Canonical execution: **WSL2 Ubuntu** from repo root; all commands in docs/plan are POSIX bash and must not depend on Windows-only tools.
- Scripts use `#!/usr/bin/env bash` + `set -euo pipefail`, quote paths, avoid GNU-only flags where a portable equivalent is trivial. Do not hardcode `/home/<user>` or `E:\...` inside repo files.
- Where OS-specific steps exist, document both WSL2/Linux and Windows PowerShell/Git Bash variants (e.g., WSL config via `%UserProfile%\.wslconfig`, `wsl.exe -l -v`). Never require `make`/bash-only commands on Windows without also documenting the direct equivalent.
- File paths in docs are repository-relative and forward-slash.

---

## 5. Deterministic verification & test rules

- Verification commands in `docs/EXECUTION_PLAN.md` are the source of truth for a step. Run them exactly; if a command is environment-broken, fix the command via plan/ADR update — never declare success with an unrun check.
- Tests must be deterministic: no real sleeps for synchronization (poll with timeouts), fixed UUIDs/seeds where helpful, isolated test data, UTC timestamps, clean Redis keys/DB state between tests. External services via compose/testcontainers are acceptable and expected; tests must clean up after themselves.
- **Never weaken assertions or thresholds** (coverage ≥ 80% on `app/api` + `app/services`, NFR-3 k6 p99 thresholds, grace/rollback checks) to make a build pass. Do not delete tests or add blanket `skip`/`xfail`/`continue-on-error` to silence failures.
- Unit tests should run without a cluster; integration tests marked `integration`; manifest tests validate YAML invariants (no `:latest`, security contexts, probes, singleton Beat).
- Evidence files record commands + summarized outputs + commit SHA; failures are recorded honestly as failures with follow-up step.

---

## 6. Security & operations guardrails

- Containers: non-root UID 10001, `readOnlyRootFilesystem: true`, `/tmp` `emptyDir`, `allowPrivilegeEscalation: false`, drop ALL capabilities, no privilege escalation; runtime image < 250 MB and no build toolchain.
- NetworkPolicies: default-deny/segmented per `docs/ARCHITECTURE.md` §4; don't add broad egress/ingress to fix a bug — fix the selector/policy with the intended dependency.
- Dev-only components (ES/Kibana without security, local credentials) must be explicitly commented/documented as dev-only and never exposed publicly; production posture requires ADR (`ST.6`).
- Logs/evidence must pass redaction checks; if a secret leaks into git history, stop, rotate the credential, and report.
- Rollbacks must be real: scripts/commands listed in each step's failure/rollback field; prefer reversible migrations; never destroy user data outside local dev volumes.

---

## 7. Documentation map & change control

| Path | Role |
|---|---|
| `README.md` | Portfolio overview, architecture summary, non-goals, quickstart (placeholder until 7.6), links |
| `ROADMAP.md` | Phase scope/order/exit criteria/non-goals/stretch/risks |
| `docs/EXECUTION_PLAN.md` | Step work queue with verification commands and checkboxes |
| `docs/ARCHITECTURE.md` | Layers, stateful/trust boundaries, schema/env/observability contracts |
| `docs/DECISIONS.md` | ADR index; every deviation/new decision appends an ADR |
| `docs/RUNBOOK.md` | Operational procedures (placeholders filled by phases 2, 5, 6, 7) |
| `docs/POSTMORTEMS/` | Incident index + template with MTTR |
| `docs/evidence/` | Acceptance evidence per step/gate |
| `CHANGELOG.md` | Keep a Changelog; update `[Unreleased]` for user-visible/deliverable changes |
| `LICENSE` | Existing repository license — do not alter |

- Any deviation from handoff, ADRs, or plan must be recorded in `DECISIONS.md` (new ADR `0017+`) and `CHANGELOG.md` in the same change.
- Do not edit planning documents to retroactively claim success; update them only with true state (e.g., checkboxes after green verification, version pins as selected).
- If a doc contains a placeholder (`TBD`, `PLACEHOLDER`), the step that owns the corresponding phase replaces it when the real procedure is verified.
