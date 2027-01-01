# HopRelay developer task runner.
# Canonical runner: WSL2 Ubuntu from the repo root (GNU Make 4.4.1, ADR-0003/ADR-0012).
# Windows alternatives from the repo root:
#   Git Bash: make <target> (or raw commands below if make is not on PATH)
#   PowerShell: wsl.exe make <target> (runs inside WSL2)
# Raw command equivalents are documented in docs/RUNBOOK.md §3; do not hide errors.

COMPOSE := docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env
IMAGE ?= hoprelay:local

.DEFAULT_GOAL := help

.PHONY: help dev-up dev-down logs migrate lint format typecheck test build k8s-up k8s-down

help: ## Show available targets
	@echo "HopRelay developer targets (canonical: WSL2 Ubuntu; see docs/RUNBOOK.md §3)"
	@echo
	@awk 'BEGIN {FS = ":.*## "}; /^[A-Za-z0-9_-]+:.*## / {printf "  %-12s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

dev-up: ## Start compose stack (build API) and wait for healthy services
	$(COMPOSE) up -d --build --wait

dev-down: ## Stop compose stack and remove containers/volumes/orphans
	$(COMPOSE) down -v --remove-orphans

logs: ## Follow compose service logs
	$(COMPOSE) logs -f --tail=100

migrate: ## Run Alembic migrations against local Postgres (functional after step 2.1)
	uv run alembic upgrade head

lint: ## Run Ruff lint checks
	uv run ruff check .

format: ## Format Python sources with Ruff
	uv run ruff format .

typecheck: ## Run mypy type checks on the app package
	uv run mypy app

test: ## Run the test suite
	uv run pytest -q

build: ## Build the local API/worker/Beat image (no registry push)
	docker build --pull -f deploy/docker/Dockerfile -t $(IMAGE) .

k8s-up: ## Placeholder (Phase 5): deploy kind cluster and HopRelay stack
	@echo "k8s-up is not implemented yet; see docs/EXECUTION_PLAN.md Phase 5 (step 5.8)."
	@exit 1

k8s-down: ## Placeholder (Phase 5): remove kind deployment resources
	@echo "k8s-down is not implemented yet; see docs/EXECUTION_PLAN.md Phase 5 (step 5.8)."
	@exit 1
