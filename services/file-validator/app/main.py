from __future__ import annotations

import logging
import asyncio
import secrets
import threading
import re
import tempfile
import time
from uuid import UUID
from typing import Annotated

from fastapi import Depends, FastAPI, Header, HTTPException, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

from .models import (
    ValidateRequest, ValidateResponse, ValidationStatus,
    ValidateTarpaulinRevisionRequest, ValidateTarpaulinRevisionResponse,
)
from .settings import Settings
from .supabase_gateway import SupabaseGateway, WriterAdmissionBusy
from .validator import FileValidator
from .exclusive_writer import SingleRequestStorage, WriterUnavailable, execute_once


LOGGER = logging.getLogger("swiftpress.file_validator.upload")


def create_app(
    settings: Settings | None = None,
    gateway: SupabaseGateway | None = None,
) -> FastAPI:
    configured_settings = settings or Settings()  # type: ignore[call-arg]
    configured_gateway = gateway or SupabaseGateway(configured_settings)
    validator = FileValidator(configured_gateway, configured_settings)
    application = FastAPI(
        title="SwiftPress File Validator",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )
    # Browser file bytes go directly to this existing service, never via Vercel.
    # Empty origins/disabled flag are the default. Tickets carry no Storage key.
    if configured_settings.exclusive_draft_writer_enabled:
        from urllib.parse import urlsplit
        origins = configured_settings.draft_upload_origins
        for origin in origins:
            parsed = urlsplit(origin)
            if (parsed.scheme != "https" and not (parsed.scheme == "http" and parsed.hostname in {"localhost", "127.0.0.1"})) or origin != f"{parsed.scheme}://{parsed.netloc}" or parsed.username or parsed.password:
                raise ValueError("Exact draft upload origins required")
        if not origins:
            raise ValueError("Draft upload origins required before enablement")
        application.add_middleware(CORSMiddleware, allow_origins=origins, allow_methods=["PUT"],
                                   allow_headers=["Authorization", "Content-Type"], allow_credentials=False)

    @application.put("/v1/draft-uploads/{attempt_id}", include_in_schema=False)
    async def upload_draft(attempt_id: UUID, request: Request) -> JSONResponse:
        if not configured_settings.exclusive_draft_writer_enabled:
            raise HTTPException(status_code=404, detail="Unavailable")
        authorization = request.headers.get("authorization", "")
        if not re.fullmatch(r"Bearer [0-9a-f]{64}", authorization):
            raise HTTPException(status_code=401, detail="Upload admission required")
        try:
            # Retry only an explicit DB rollback before claim acquisition. Lost
            # acknowledgments and claimed/unknown writers must never be replayed.
            for retry in range(3):
                try:
                    admission = await run_in_threadpool(configured_gateway.claim_managed_write, attempt_id, authorization[7:])
                    break
                except WriterAdmissionBusy:
                    if retry == 2:
                        raise
                    await asyncio.sleep(0.1 * (retry + 1))
        except Exception as error:
            LOGGER.warning("Managed upload admission unavailable: %s", type(error).__name__)
            raise HTTPException(status_code=409, detail="Upload admission unavailable") from None
        try:
            if request.headers.get("content-type") != admission.mime_type:
                raise WriterUnavailable("Declared MIME type changed")
            # Size comes from the authoritative service catalog admission. No
            # 4.5MB cap, base64 or whole-file buffering is introduced here.
            with tempfile.TemporaryFile(mode="w+b") as staged:
                received = 0
                last_presence = time.monotonic()
                async for chunk in request.stream():
                    received += len(chunk)
                    if received > admission.size_bytes:
                        raise WriterUnavailable("Declared file size exceeded")
                    await run_in_threadpool(staged.write, chunk)
                    now = time.monotonic()
                    if chunk and now-last_presence>=240:
                        await run_in_threadpool(configured_gateway.renew_managed_write_presence, admission)
                        last_presence = now
                if received != admission.size_bytes:
                    raise WriterUnavailable("Incomplete upload body")
                transport = SingleRequestStorage(configured_settings.supabase_url,
                    configured_settings.supabase_service_role_key.get_secret_value())
                await run_in_threadpool(execute_once, admission, staged, configured_gateway, transport)
        except BaseException as error:
            LOGGER.warning("Managed upload outcome unavailable: %s", type(error).__name__)
            # This observation can succeed ONLY while still receiving. Once a
            # Storage write may have started the DB refuses a no-write claim.
            try:
                await run_in_threadpool(configured_gateway.observe_managed_write, admission, "not_started")
            except Exception:
                pass
            if not isinstance(error, Exception):
                raise
            raise HTTPException(status_code=503, detail="Upload outcome unavailable; refresh before retrying") from None
        return JSONResponse({"protocol": 1, "attempt_id": str(attempt_id), "status": "accepted"},
                            headers={"Cache-Control": "no-store"})

    def require_internal_auth(
        authorization: Annotated[str | None, Header()] = None,
    ) -> None:
        prefix = "Bearer "
        supplied = (
            authorization[len(prefix) :]
            if authorization is not None and authorization.startswith(prefix)
            else ""
        )
        expected = (
            configured_settings.swiftpress_validator_shared_secret.get_secret_value()
        )
        if not supplied or not secrets.compare_digest(supplied, expected):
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
        except Exception:
            return JSONResponse(status_code=503, content={"status": "unavailable"})
        finally:
            readiness_lock.release()
        return JSONResponse(status_code=200, content={"status": "ready"})

    @application.get("/healthz", include_in_schema=False)
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    @application.post(
        "/v1/validate",
        response_model=ValidateResponse,
        dependencies=[Depends(require_internal_auth)],
        include_in_schema=False,
    )
    def validate_file(request: ValidateRequest) -> ValidateResponse | JSONResponse:
        response = validator.validate(request.file_id)
        if response.status is ValidationStatus.PENDING and response.retryable:
            return JSONResponse(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                content=response.model_dump(mode="json"),
            )
        return response

    @application.post(
        "/v1/validate-tarpaulin-revision",
        response_model=ValidateTarpaulinRevisionResponse,
        dependencies=[Depends(require_internal_auth)],
        include_in_schema=False,
    )
    def validate_tarpaulin_revision(
        request: ValidateTarpaulinRevisionRequest,
    ) -> ValidateTarpaulinRevisionResponse | JSONResponse:
        response = validator.validate_tarpaulin_revision(request)
        if response.status == "pending" and response.retryable:
            return JSONResponse(status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                                content=response.model_dump(mode="json"))
        return response

    return application


app = create_app()
