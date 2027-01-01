"""Tests for the developer task runner (Makefile) contract."""

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
MAKEFILE = REPO_ROOT / "Makefile"

REQUIRED_TARGETS = {
    "help",
    "dev-up",
    "dev-down",
    "logs",
    "migrate",
    "lint",
    "format",
    "typecheck",
    "test",
    "build",
    "k8s-up",
    "k8s-down",
}


def _makefile_text() -> str:
    return MAKEFILE.read_text(encoding="utf-8")


def test_makefile_declares_required_targets_and_phony_entries() -> None:
    text = _makefile_text()
    targets = set(re.findall(r"^([A-Za-z0-9_-]+):", text, flags=re.MULTILINE))
    assert targets >= REQUIRED_TARGETS

    phony_match = re.search(r"^\.PHONY:\s*(.+)$", text, flags=re.MULTILINE)
    assert phony_match is not None
    phony = set(phony_match.group(1).split())
    assert phony >= REQUIRED_TARGETS


def test_makefile_default_goal_is_help_and_targets_are_documented() -> None:
    text = _makefile_text()
    assert ".DEFAULT_GOAL := help" in text
    assert "up -d --build --wait" in text
    assert "down -v --remove-orphans" in text
    assert "uv run alembic upgrade head" in text
    assert "uv run ruff check ." in text
    assert "uv run ruff format ." in text
    assert "uv run mypy app" in text
    assert "uv run pytest -q" in text
    assert "docker build --pull -f deploy/docker/Dockerfile -t $(IMAGE) ." in text
    assert ":latest" not in text

    for target in REQUIRED_TARGETS:
        assert re.search(rf"^{re.escape(target)}:.*##\s+\S", text, flags=re.MULTILINE), target


def test_makefile_compose_commands_use_dev_compose_and_env_file() -> None:
    text = _makefile_text()
    assert (
        "COMPOSE := docker compose -f deploy/compose/docker-compose.dev.yml --env-file .env" in text
    )
    assert "IMAGE ?= hoprelay:local" in text
