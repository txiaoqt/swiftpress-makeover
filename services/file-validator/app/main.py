from __future__ import annotations

import secrets
from typing import Annotated

from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.responses import JSONResponse

from .models import (
    ValidateRequest, ValidateResponse, ValidationStatus,
    ValidateTarpaulinRevisionRequest, ValidateTarpaulinRevisionResponse,
)
from .settings import Settings
from .supabase_gateway import SupabaseGateway
from .validator import FileValidator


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
