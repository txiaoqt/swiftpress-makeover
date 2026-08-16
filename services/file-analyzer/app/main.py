from __future__ import annotations

import secrets
from typing import Annotated

from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.responses import JSONResponse

from .models import AnalyzeOutcome, AnalyzeRequest, AnalyzeResponse
from .orchestrator import AnalysisOrchestrator
from .settings import Settings
from .supabase_gateway import SupabaseGateway


def constant_time_secret_matches(supplied: str, expected: str) -> bool:
    return bool(supplied) and secrets.compare_digest(supplied, expected)


def create_app(
    settings: Settings | None = None,
    gateway: SupabaseGateway | None = None,
) -> FastAPI:
    configured_settings = settings or Settings()  # type: ignore[call-arg]
    configured_gateway = gateway or SupabaseGateway(configured_settings)
    orchestrator = AnalysisOrchestrator(configured_gateway, configured_settings)
    application = FastAPI(
        title="SwiftPress File Analyzer",
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )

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

    @application.get("/healthz", include_in_schema=False)
    def healthz() -> dict[str, str]:
        return {"status": "ok"}

    @application.post(
        "/v1/analyze",
        response_model=AnalyzeResponse,
        dependencies=[Depends(require_internal_auth)],
        include_in_schema=False,
    )
    def analyze_file(request: AnalyzeRequest) -> AnalyzeResponse | JSONResponse:
        response = orchestrator.analyze(request.file_id)
        http_status = {
            AnalyzeOutcome.COMPLETED: status.HTTP_200_OK,
            AnalyzeOutcome.FAILED: status.HTTP_200_OK,
            AnalyzeOutcome.UNSUPPORTED: status.HTTP_501_NOT_IMPLEMENTED,
            AnalyzeOutcome.IN_PROGRESS: status.HTTP_409_CONFLICT,
            AnalyzeOutcome.RETRYABLE: status.HTTP_503_SERVICE_UNAVAILABLE,
        }[response.status]
        if http_status != status.HTTP_200_OK:
            return JSONResponse(
                status_code=http_status,
                content=response.model_dump(mode="json"),
            )
        return response

    return application


app = create_app()
