"""Tests for environment and `.env` backed application settings."""

import re
from pathlib import Path

import pytest

from app.config import Settings

REPO_ROOT = Path(__file__).resolve().parents[1]
ENV_EXAMPLE = REPO_ROOT / ".env.example"
_ENV_KEY = re.compile(r"^[A-Z][A-Z0-9_]*$")


def _example_env_names() -> set[str]:
    names: set[str] = set()
    for raw_line in ENV_EXAMPLE.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if line.startswith("#"):
            line = line.lstrip("#").strip()
        if "=" not in line:
            continue
        key = line.split("=", 1)[0].strip()
        if _ENV_KEY.fullmatch(key):
            names.add(key)
    return names


def test_settings_declares_every_env_example_name() -> None:
    example_names = _example_env_names()

    assert example_names
    assert example_names <= {name.upper() for name in Settings.model_fields}


def test_defaults_are_local_and_secrets_are_unset(monkeypatch: pytest.MonkeyPatch) -> None:
    for name in _example_env_names():
        monkeypatch.delenv(name, raising=False)

    settings = Settings(_env_file=None)

    assert settings.app_env == "development"
    assert settings.redis_url == "redis://localhost:6379/0"
    assert settings.redis_state_url is None
    assert settings.celery_broker_url == "redis://localhost:6379/1"
    assert settings.celery_result_backend == "redis://localhost:6379/2"
    assert settings.minio_endpoint == "http://localhost:9000"
    assert settings.minio_public_endpoint == "http://localhost:9000"
    assert settings.minio_bucket == "reports"
    assert settings.jwt_access_ttl_seconds == 900
    assert settings.jwt_refresh_ttl_seconds == 604800
    assert settings.base_url == "http://localhost:8000"
    assert settings.log_level == "INFO"
    assert settings.rate_limit_create_anon == "10/min"
    assert settings.rate_limit_create_auth == "60/min"
    assert settings.rate_limit_redirect_per_ip == "6000/min"
    for secret_field in (
        "database_url",
        "minio_access_key",
        "minio_secret_key",
        "jwt_secret",
        "ip_hash_salt",
        "test_database_url",
    ):
        assert getattr(settings, secret_field) is None
    assert settings.test_redis_url is None


def test_environment_variables_override_defaults(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("BASE_URL", "https://env.example")
    monkeypatch.setenv("JWT_ACCESS_TTL_SECONDS", "120")
    monkeypatch.setenv("IP_HASH_SALT", "test-only-placeholder")

    settings = Settings(_env_file=None)

    assert settings.base_url == "https://env.example"
    assert settings.jwt_access_ttl_seconds == 120
    assert settings.ip_hash_salt is not None
    assert settings.ip_hash_salt.get_secret_value() == "test-only-placeholder"


def test_settings_reads_dotenv_file(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    for name in ("BASE_URL", "JWT_SECRET", "REDIS_STATE_URL"):
        monkeypatch.delenv(name, raising=False)
    env_file = tmp_path / ".env"
    env_file.write_text(
        "BASE_URL=https://dotenv.example\n"
        "JWT_SECRET=test-only-placeholder\n"
        "REDIS_STATE_URL=redis://localhost:6379/3\n",
        encoding="utf-8",
    )

    settings = Settings(_env_file=env_file)

    assert settings.base_url == "https://dotenv.example"
    assert settings.jwt_secret is not None
    assert settings.jwt_secret.get_secret_value() == "test-only-placeholder"
    assert settings.redis_state_url == "redis://localhost:6379/3"
