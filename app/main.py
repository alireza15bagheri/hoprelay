"""FastAPI application factory for HopRelay."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.responses import HTMLResponse

from app.config import Settings, get_settings

LANDING_HTML = """<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>HopRelay</title>
  </head>
  <body>
    <h1>HopRelay</h1>
    <p>Stateless URL shortener with asynchronous click analytics.</p>
    <p><a href="/docs">API documentation</a></p>
  </body>
</html>
"""


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    """Startup/shutdown placeholder; no authoritative state is kept in memory."""
    yield


def create_app(settings: Settings | None = None) -> FastAPI:
    """Build a configured FastAPI application instance."""
    app_settings = settings if settings is not None else get_settings()
    application = FastAPI(
        title="HopRelay",
        description="Stateless URL shortener with asynchronous click analytics",
        version="0.1.0",
        lifespan=lifespan,
    )
    application.state.settings = app_settings

    @application.get("/", response_class=HTMLResponse, include_in_schema=False)
    def landing_page() -> HTMLResponse:
        return HTMLResponse(content=LANDING_HTML)

    @application.get("/healthz")
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    return application


app = create_app()
