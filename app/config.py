"""Application configuration loaded from environment variables and `.env`."""

from functools import lru_cache

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Runtime settings for HopRelay.

    Non-secret settings carry local-development defaults so the app can boot
    without a `.env` file. Secret-bearing settings default to ``None`` and must
    be supplied through the environment or a local `.env` when a feature needs
    them; no secret value is hardcoded in source.
    """

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        env_ignore_empty=True,
        extra="ignore",
    )

    # Core application
    app_env: str = "development"
    database_url: SecretStr | None = None
    redis_url: str = "redis://localhost:6379/0"
    redis_state_url: str | None = None
    celery_broker_url: str = "redis://localhost:6379/1"
    celery_result_backend: str = "redis://localhost:6379/2"

    # Object storage (MinIO)
    minio_endpoint: str = "http://localhost:9000"
    minio_public_endpoint: str = "http://localhost:9000"
    minio_access_key: SecretStr | None = None
    minio_secret_key: SecretStr | None = None
    minio_bucket: str = "reports"

    # Authentication
    jwt_secret: SecretStr | None = None
    jwt_access_ttl_seconds: int = Field(default=900, gt=0)
    jwt_refresh_ttl_seconds: int = Field(default=604800, gt=0)

    # Privacy
    ip_hash_salt: SecretStr | None = None

    # Public URLs and logging
    base_url: str = "http://localhost:8000"
    log_level: str = "INFO"

    # Rate limits
    rate_limit_create_anon: str = "10/min"
    rate_limit_create_auth: str = "60/min"
    rate_limit_redirect_per_ip: str = "6000/min"

    # Test-only (never set in production)
    test_database_url: SecretStr | None = None
    test_redis_url: str | None = None


@lru_cache
def get_settings() -> Settings:
    """Return the process-wide cached settings instance."""
    return Settings()
