from __future__ import annotations

import secrets
import threading
from contextlib import asynccontextmanager
from collections.abc import AsyncIterator
from typing import Annotated

from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

from .models import AnalyzeOutcome, AnalyzeRequest, AnalyzeResponse
from .orchestrator import AnalysisOrchestrator
from .settings import Settings
from .supabase_gateway import SupabaseGateway
from .worker import DurableAnalysisWorker
from .dispatch import AnalysisDispatcher
from .service_bus import ServiceBusTransport


def constant_time_secret_matches(supplied: str, expected: str) -> bool:
    return bool(supplied) and secrets.compare_digest(supplied, expected)


def create_app(
    settings: Settings | None = None,
    gateway: SupabaseGateway | None = None,
    *,
    start_worker: bool = False,
    publisher=None,
) -> FastAPI:
    configured_settings = settings or Settings()  # type: ignore[call-arg]
    configured_gateway = gateway or SupabaseGateway(configured_settings)
    orchestrator = AnalysisOrchestrator(configured_gateway, configured_settings)
    transport = publisher or ServiceBusTransport(configured_settings)
    dispatcher = AnalysisDispatcher(configured_gateway, transport, configured_settings)
    durable_worker = (
        DurableAnalysisWorker(configured_gateway, orchestrator, configured_settings)
        if start_worker
        else None
    )

    @asynccontextmanager
    async def lifespan(_application: FastAPI) -> AsyncIterator[None]:
        if start_worker:
            assert durable_worker is not None
            await durable_worker.start()
        try:
            yield
        finally:
            if start_worker:
                assert durable_worker is not None
                await durable_worker.stop()
            if isinstance(transport, ServiceBusTransport):
                transport.close()

    application = FastAPI(
        title="SwiftPress File Analyzer",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
        lifespan=lifespan,
    )
    application.state.durable_worker = durable_worker

    def require_internal_auth(
        authorization: Annotated[str | None, Header()] = None,
    ) -> None:
        prefix = "Bearer "
        supplied = (
            authorization[len(prefix) :]
            if authorization is not None and authorization.startswith(prefix)
            else ""
        )
        expected = configured_settings.swiftpress_afa_shared_secret.get_secret_value()
        if not constant_time_secret_matches(supplied, expected):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Unauthorized",
                headers={"WWW-Authenticate": "Bearer"},
            )

    readiness_lock = threading.Lock()

    @application.get("/readyz", dependencies=[Depends(require_internal_auth)], include_in_schema=False)
    def readyz() -> JSONResponse:
        if not readiness_lock.acquire(blocking=False):
            return JSONResponse(status_code=503, content={"status": "unavailable"})
        try:
            configured_gateway.check_readiness()
            transport.check_readiness()
        except Exception:
            return JSONResponse(status_code=503, content={"status": "unavailable"})
        finally:
            readiness_lock.release()
        return JSONResponse(status_code=200, content={"status": "ready"})

    @application.get("/healthz", include_in_schema=False)
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    @application.post(
        "/v1/analyze",
        response_model=AnalyzeResponse,
        dependencies=[Depends(require_internal_auth)],
        include_in_schema=False,
    )
    async def analyze_file(request: AnalyzeRequest) -> AnalyzeResponse | JSONResponse:
        response = await run_in_threadpool(dispatcher.request, request.file_id)
        http_status = {
            AnalyzeOutcome.QUEUED: status.HTTP_202_ACCEPTED,
            AnalyzeOutcome.COMPLETED: status.HTTP_200_OK,
            AnalyzeOutcome.FAILED: status.HTTP_200_OK,
            AnalyzeOutcome.UNSUPPORTED: status.HTTP_501_NOT_IMPLEMENTED,
            AnalyzeOutcome.IN_PROGRESS: status.HTTP_409_CONFLICT,
            AnalyzeOutcome.RETRYABLE: status.HTTP_503_SERVICE_UNAVAILABLE,
            AnalyzeOutcome.CANCELED: status.HTTP_200_OK,
        }[response.status]
        if http_status != status.HTTP_200_OK:
            return JSONResponse(
                status_code=http_status,
                content=response.model_dump(mode="json"),
            )
        return response

    return application


app = create_app()
