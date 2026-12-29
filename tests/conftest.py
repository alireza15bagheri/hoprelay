"""Shared pytest fixtures."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


@pytest.fixture
def client() -> Iterator[TestClient]:
    """Yield a TestClient for a fresh app using deterministic defaults."""
    app = create_app(Settings(_env_file=None))
    with TestClient(app) as test_client:
        yield test_client
