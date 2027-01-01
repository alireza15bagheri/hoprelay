# Changelog

All notable changes to **HopRelay** (repository `hoprelay`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). No release has been cut yet; `v1.0.0` is planned at step `7.7`.

## [Unreleased]

### Added

- **Step 1.1 — Workstation preflight (2026-12-24):** added `scripts/preflight.sh` and `docs/evidence/1.1-preflight.md`; WSL2 Ubuntu-26.04 capacity baseline passed with risks (host 7.76 GiB RAM, 12 logical CPUs, 59.25 GiB free; missing `make`, `k6`, `uv`, and Python 3.12 recorded for later steps); ADR-0003 updated with measured values.
- **Step 1.2 — WSL2 toolchain provisioned (2026-12-25):** pinned `uv` 0.14.0 (SHA-256 verified), Python 3.12.16 via `uv python install`, GNU Make 4.4.1 (Ubuntu package 4.4.1-3) in per-user `~/.local/bin`; verified Docker Engine 29.10.2/Compose v5.8.1 daemon active and git 2.53.0; evidence in `docs/evidence/1.2-toolchain.md`.
- **Step 1.3 — Repository scaffold & project metadata (2026-12-26):** added `pyproject.toml` with `core`/`dev` dependency groups (all handoff §7 stack plus `pytest-cov`/`pip-audit`; `geoip2` omitted as optional v1 non-goal), committed `uv.lock` (126 packages), `.python-version` (3.12), `.gitignore`, `.dockerignore`, `.editorconfig`, placeholder-only `.env.example` (all handoff §13 names + planning/test variables), `.pre-commit-config.yaml` (pinned v6.0.0 hooks + local ruff/mypy via `uv run --frozen`), and package markers `app/__init__.py` / `tests/__init__.py`; evidence in `docs/evidence/1.3-scaffold.md`.
- **Step 1.4 — FastAPI skeleton, settings & health endpoint (2026-12-27):** added `app/config.py` (pydantic-settings for every `.env.example` name; local defaults for non-secrets, optional `SecretStr` secrets), `app/main.py` (`create_app()` factory, lifespan placeholder, `/` HTML landing linking `/docs`, `/healthz` → `{"status":"ok"}`, module-level `app`), `tests/conftest.py`, `tests/test_health.py`, and `tests/test_config.py`; evidence in `docs/evidence/1.4-api-skeleton.md`.
- **Step 1.5 — Multi-stage non-root container image (2026-12-29):** added `deploy/docker/Dockerfile` with pinned `python:3.12-slim-bookworm@sha256:632b142d...` and `ghcr.io/astral-sh/uv:0.14.0@sha256:63f07325...` bases, builder installing locked core dependencies into `/opt/venv`, and a minimal `scratch` runtime assembled from the pinned Python runtime with `tini` PID 1, `USER 10001:10001`, no shell/package manager, read-only-root-FS compatibility, and default API `CMD` (`uvicorn ... --no-access-log`); image is 223,783,342 bytes (<250 MB); finalized `.dockerignore` env/VCS exclusions; evidence in `docs/evidence/1.5-image.md`; ADR-0012 pinned-base note and ADR-0018 recorded.
- **Step 1.6 — Local compose dev stack (2026-12-31):** added `deploy/compose/docker-compose.dev.yml` with pinned `postgres:16.16-bookworm`, `redis:7.4.12-bookworm` (`appendonly yes`, ADR-0008 DB layout), pinned `pgsty/silo:RELEASE.2026-12-26T00-00-00Z` as the maintained MinIO-compatible object store (ADR-0019; upstream MinIO community images are no longer anonymously pullable), `minio-init` creating private `reports` bucket, and `hoprelay:local` API built from `deploy/docker/Dockerfile`; added named volumes, bridge network, healthchecks, service-DNS container URLs with host-local `.env` values (`MINIO_PUBLIC_ENDPOINT=http://localhost:9000`); created gitignored local `.env` and documented `POSTGRES_PASSWORD` bootstrap requirement in `.env.example`; updated `docs/RUNBOOK.md` local bring-up and evidence in `docs/evidence/1.6-compose.md`; ADR-0019 recorded.
- **Step 1.7 — Developer task runner (2027-01-01):** added `Makefile` (`help` default; `dev-up`, `dev-down`, `logs`, `migrate`, `lint`, `format`, `typecheck`, `test`, `build`, and explicit non-zero `k8s-up`/`k8s-down` placeholders; all `.PHONY`; `IMAGE ?= hoprelay:local`; no `:latest`), wrapping the verified compose and `uv` commands with cross-platform alternatives documented in `docs/RUNBOOK.md` §3; added `tests/test_devtools.py` Makefile contract tests; updated `README.md` local quickstart/status, `docs/RUNBOOK.md`, `docs/EXECUTION_PLAN.md`, and evidence in `docs/evidence/1.7-devtools.md`; no ADR required (tasks follow ADR-0012).
- **Planning baseline (2026-12-24):** repository prepared before implementation with:
  - `README.md` portfolio overview, architecture summary, non-goals, target quickstart contract, and document/evidence links.
  - `ROADMAP.md` phase-level scope, dependency order, exit criteria, non-goals, risks, and stretch goals.
  - `docs/EXECUTION_PLAN.md` dependency-ordered work queue (`1.1`–`7.7` plus non-blocking stretch workstreams `ST.1`–`ST.10`), each step with goal, prerequisites, primary artifacts, exact verification commands, failure/rollback check, and doc update targets; includes handoff scope/FR/NFR traceability.
  - `docs/ARCHITECTURE.md` layer diagram, stateful data boundaries, trust boundaries, request flows, lifecycle/Kubernetes topology, and observability contract.
  - `docs/DECISIONS.md` ADR index (ADR-0001 … ADR-0017) locking handoff defaults and provisional gap-resolution decisions (host capacity profile, phase reorder, local kind/ingress, dev-only ES/Kibana, Redis DB layout, rollup dimension tables/exports, redirect resilience/rate-limit/client-IP trust, toolchain, ownership, secrets, privacy, MinIO public endpoint, HopRelay naming).
  - `AGENTS.md` AI coding guardrails and daily step execution protocol.
  - `docs/RUNBOOK.md` starter operational structure (health/readiness checks, bring-up order, rollback/backup placeholders, failure playbooks).
  - `docs/POSTMORTEMS/` index and template with MTTR fields.
  - `docs/evidence/README.md` evidence conventions and acceptance gate index.

### Changed

- **Naming correction (2026-12-25):** standardized the product name to **HopRelay** and all derived identifiers, paths, commands, and documentation on `hoprelay` (database, Elasticsearch index/ILM/template names, kind cluster, Kubernetes namespace, `hoprelay.local`, image tags, Helm chart path) per ADR-0017; the source handoff file `E:\projects\HopRelay.md` was corrected as well.
- Milestone execution order (handoff M6 Kubernetes platform before M5 logging pipeline; chaos/load after observability) recorded in ADR-0004; total scope unchanged.
- Handoff M6 chaos checks (pod kill/rolling update) deferred to step `7.3` after Phase 6 observability is verified.

### Fixed

- Nothing yet (pre-implementation).

### Security

- Recorded planning defaults: host has no Docker/kind/kubectl/make/Python 3.12 provisioned yet (steps `1.2`/`5.1`); Elasticsearch/Kibana are dev-only with security disabled and port-forward-only access; secrets remain placeholder-only in committed templates; logging redaction requirements documented (no raw IPs/tokens/presigned URLs).

[Unreleased]: https://github.com/alireza15bagheri/hoprelay/commits/main
