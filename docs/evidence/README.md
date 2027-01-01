# Acceptance Evidence

**Purpose:** Store verifiable, reproducible evidence that each execution-plan step/gate was completed. Evidence is written **during** the step after verification passes (never pre-dated or fabricated).

---

## File naming & format

- One Markdown file per step/evidence artifact: `docs/evidence/<step-id>-<slug>.md` (e.g., `docs/evidence/1.9-phase-1-gate.md`). Scripts may also emit JSON/PNG (e.g., `7.5-k6-summary.json`); reference them from the Markdown file.
- Required header in every evidence file:
  ```markdown
  # Evidence — Step <ID>: <Title>
  - Timestamp (UTC): YYYY-MM-DDTHH:MM:SSZ
  - Commit: <git rev-parse HEAD>
  - Environment: <WSL2 Ubuntu / kernel / Docker / kind / host RAM-CPU-disk>
  - Executor: <agent/human>
  ```
- Include **exact commands run** and **summarized outputs** (exit codes, key lines, HTTP statuses, test counts/coverage, latency summaries), not only a claim of success.
- Redaction is mandatory: no passwords, tokens/JWTs, `Authorization` headers, presigned URL query strings, raw client IPs, or secret values. Summarize only.
- Evidence can include links to CI runs, Kibana queries/screenshots (redacted), JSON summaries (k6), and `kubectl`/test outputs.
- If a verification fails, record the failure honestly (command, exit code, error excerpt, next action). Do not mark the step `[x]`.

## Gate evidence index (to be filled as steps execute)

| Step | Evidence file | Status | Notes |
|---|---|---|---|
| 1.1 | `1.1-preflight.md` | Complete (PASS WITH RISKS) | Host 7.76 GiB RAM / 12 CPUs / 59.25 GiB free; missing `make`, `k6`, `uv`, `python3.12` tracked |
| 1.2 | `1.2-toolchain.md` | Complete (PASS) | Pinned `uv` 0.14.0, Python 3.12.16, GNU Make 4.4.1, Docker 29.10.2/Compose v5.8.1, git 2.53.0 |
| 1.3 | `1.3-scaffold.md` | Complete (PASS) | `pyproject.toml` core/dev groups, `uv.lock` (126 packages), quality configs, placeholder `.env.example` |
| 1.4 | `1.4-api-skeleton.md` | Complete (PASS) | FastAPI factory, `/healthz`, `/` landing → `/docs`, settings for all env names, 6 tests |
| 1.5 | `1.5-image.md` | Complete (PASS) | Multi-stage pinned-base image, `tini` PID 1, UID 10001, 223,783,342 bytes, `/healthz` ok; no shell/package manager; read-only FS smoke passed |
| 1.6 | `1.6-compose.md` | Complete (PASS) | Compose stack Postgres/Redis/Silo(MinIO-compatible)/minio-init/API healthy, private `reports` bucket, `/healthz`, Redis PONG, Postgres accepting, bucket-ok; ADR-0019 Silo deviation |
| 1.7 | `1.7-devtools.md` | Complete (PASS) | Makefile targets (`help` default, dev-up/down, logs, migrate, lint, format, typecheck, test, build, k8s placeholders), `.PHONY`, compose/uv wrappers; 9 tests passed; cross-platform raw commands documented |
| 1.9 | `1.9-phase-1-gate.md` | Pending | Phase 1 gate |
| 2.7 | `2.7-phase-2-gate.md` | Pending | Phase 2 gate |
| 3.4 | `3.4-phase-3-gate.md` | Pending | Phase 3 gate |
| 4.6 | `4.6-phase-4-gate.md` | Pending | Phase 4 gate |
| 5.9 | `5.9-phase-5-gate.md` | Pending | Phase 5 gate |
| 6.6 | `6.6-phase-6-gate.md` | Pending | Phase 6 gate |
| 7.2 | `7.2-failure-drills.md` | Pending | Failure injection |
| 7.3 | `7.3-statelessness-evidence.md` | Pending | Handoff §9 13-row table required |
| 7.4 | `7.4-security-audit.md` | Pending | Security pass |
| 7.5 | `7.5-k6-results.md` + `7.5-k6-summary.json` | Pending | NFR-3 thresholds |
| 7.6 | `7.6-release-readiness.md` | Pending | Docs/CI/<30 min bring-up |
| 7.7 | `7.7-final-acceptance.md`, `7.7-execution-report.md` | Pending | Final audit + report |

> Update this index after each gate. The final audit step `7.7` verifies every required evidence file exists and is non-empty.
