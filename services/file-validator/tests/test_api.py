from __future__ import annotations

import os
from uuid import UUID

from fastapi.testclient import TestClient

os.environ.setdefault("SUPABASE_URL", "http://127.0.0.1:54321")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "server-only-test-key")
os.environ.setdefault("SWIFTPRESS_VALIDATOR_SHARED_SECRET", "internal-test-secret")
os.environ.setdefault("LIBREOFFICE_BINARY", "/usr/bin/libreoffice")

from app.main import create_app  # noqa: E402
from app.models import CanonicalArtifactState, ValidationContext, ValidationStatus  # noqa: E402
from app.settings import Settings  # noqa: E402
from app.supabase_gateway import GatewayUnavailable  # noqa: E402


FILE_ID = UUID("00000000-0000-0000-0000-000000000301")


def terminal_context(status: ValidationStatus) -> ValidationContext:
    return ValidationContext(
        file_id=FILE_ID,
        submission_id=UUID("00000000-0000-0000-0000-000000000302"),
        service_code="bw_print",
        original_file_name="safe.pdf",
        mime_type="application/pdf",
        extension="pdf",
        size_bytes=100,
        original_bucket="order-files",
        original_object_path="registered/customer/submission/1",
        validation_status=status,
        validation_message="Safe invalid reason." if status is ValidationStatus.INVALID else None,
        sha256_hex=None,
        page_count=None,
        preview_bucket=None,
        preview_object_path=None,
        preview_generated_at=None,
        maximum_file_size_bytes=104_857_600,
        allowed_extensions=["pdf", "docx"],
        allowed_mime_types=[
            "application/pdf",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        ],
    )


class ApiGateway:
    def __init__(self, status: ValidationStatus = ValidationStatus.VALID) -> None:
        self.context = terminal_context(status)
        self.context_error = False

    def get_validation_context(self, _file_id: UUID) -> ValidationContext:
        if self.context_error:
            raise GatewayUnavailable("unavailable")
        return self.context

    def get_canonical_artifact_state(self, file_id: UUID) -> CanonicalArtifactState:
        return CanonicalArtifactState(file_id=file_id, canonical_sha256_hex="a" * 64)


def client(gateway: ApiGateway | None = None) -> TestClient:
    # Other test modules also import app.main and establish synthetic defaults.
    # Bind this fixture explicitly instead of depending on collection order.
    configured = Settings.model_validate({
        "SUPABASE_URL": "http://127.0.0.1:9",
        "SUPABASE_SERVICE_ROLE_KEY": "server-only-test-key",
        "SWIFTPRESS_VALIDATOR_SHARED_SECRET": "internal-test-secret",
        "LIBREOFFICE_BINARY": "/usr/bin/libreoffice",
        "SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED": False,
        "SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED": False,
    })
    application = create_app(configured, gateway or ApiGateway())  # type: ignore[arg-type]
    return TestClient(application)


def auth_headers(secret: str = "internal-test-secret") -> dict[str, str]:
    return {"Authorization": f"Bearer {secret}"}


def test_health_is_available_without_credentials() -> None:
    response = client().get("/healthz")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_missing_secret_is_unauthorized() -> None:
    response = client().post("/v1/validate", json={"file_id": str(FILE_ID)})
    assert response.status_code == 401
    assert response.json() == {"detail": "Unauthorized"}


def test_wrong_secret_is_unauthorized_and_not_echoed() -> None:
    response = client().post(
        "/v1/validate",
        headers=auth_headers("wrong-secret"),
        json={"file_id": str(FILE_ID)},
    )
    assert response.status_code == 401
    assert "wrong-secret" not in response.text
    assert "internal-test-secret" not in response.text


def test_valid_internal_request_returns_minimal_terminal_result() -> None:
    response = client().post(
        "/v1/validate",
        headers=auth_headers(),
        json={"file_id": str(FILE_ID)},
    )
    assert response.status_code == 200
    assert response.json() == {
        "file_id": str(FILE_ID),
        "status": "valid",
        "retryable": False,
        "message": None,
    }


def test_malformed_uuid_is_rejected() -> None:
    response = client().post(
        "/v1/validate",
        headers=auth_headers(),
        json={"file_id": "not-a-uuid"},
    )
    assert response.status_code == 422


def test_caller_cannot_supply_trusted_validation_facts() -> None:
    response = client().post(
        "/v1/validate",
        headers=auth_headers(),
        json={"file_id": str(FILE_ID), "service_code": "photo_print"},
    )
    assert response.status_code == 422


def test_retryable_dependency_failure_returns_safe_pending_response() -> None:
    gateway = ApiGateway()
    gateway.context_error = True
    response = client(gateway).post(
        "/v1/validate",
        headers=auth_headers(),
        json={"file_id": str(FILE_ID)},
    )
    body = response.json()
    assert response.status_code == 503
    assert body["status"] == "pending"
    assert body["retryable"] is True
    assert "127.0.0.1" not in response.text
    assert "server-only-test-key" not in response.text


def test_docs_redoc_and_openapi_are_disabled() -> None:
    api = client()
    assert api.get("/docs").status_code == 404
    assert api.get("/redoc").status_code == 404
    assert api.get("/openapi.json").status_code == 404
