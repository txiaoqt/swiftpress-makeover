from __future__ import annotations

from uuid import UUID

from fastapi.testclient import TestClient

from app.main import constant_time_secret_matches, create_app
from app.models import AnalysisState
from app.settings import Settings


FILE_ID = UUID("00000000-0000-0000-0000-000000000701")
ANALYSIS_ID = UUID("00000000-0000-0000-0000-000000000702")


class ApiGateway:
    def __init__(self) -> None:
        self.calls: list[str] = []

    def queue_analysis(self, _file_id: UUID) -> UUID:
        self.calls.append("queue")
        return ANALYSIS_ID

    def get_analysis_state(self, _analysis_id: UUID) -> AnalysisState:
        self.calls.append("state")
        return AnalysisState.model_validate(
            {
                "analysis_id": ANALYSIS_ID,
                "file_id": FILE_ID,
                "service_code": "book_binding",
                "status": "completed",
                "engine_version": "afa-book-binding-test-v1",
                "validated_page_count": 3,
                "total_pages": 3,
                "summary": {},
                "error_code": None,
                "error_message": None,
                "started_at": None,
                "completed_at": "2026-08-14T00:00:00Z",
                "page_analysis_count": 0,
            }
        )


def client(settings: Settings, gateway: ApiGateway | None = None) -> tuple[TestClient, ApiGateway]:
    configured_gateway = gateway or ApiGateway()
    application = create_app(settings, configured_gateway)  # type: ignore[arg-type]
    return TestClient(application), configured_gateway


def headers(secret: str = "afa-internal-test-secret") -> dict[str, str]:
    return {"Authorization": f"Bearer {secret}"}


def test_health_is_public_and_minimal(settings: Settings) -> None:
    api, _ = client(settings)
    assert api.get("/healthz").json() == {"status": "ok"}


def test_missing_auth_is_denied_before_database_work(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post("/v1/analyze", json={"file_id": str(FILE_ID)})
    assert response.status_code == 401
    assert gateway.calls == []


def test_wrong_auth_is_denied_without_secret_echo(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post(
        "/v1/analyze", headers=headers("wrong-secret"), json={"file_id": str(FILE_ID)}
    )
    assert response.status_code == 401
    assert "wrong-secret" not in response.text
    assert "afa-internal-test-secret" not in response.text
    assert gateway.calls == []


def test_malformed_bearer_header_is_denied(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post(
        "/v1/analyze",
        headers={"Authorization": "Basic credentials"},
        json={"file_id": str(FILE_ID)},
    )
    assert response.status_code == 401
    assert gateway.calls == []


def test_correct_auth_accepts_file_id_only(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post(
        "/v1/analyze", headers=headers(), json={"file_id": str(FILE_ID)}
    )
    assert response.status_code == 200
    assert response.json()["status"] == "completed"
    assert gateway.calls == ["queue", "state"]


def test_invalid_uuid_is_rejected_before_database_work(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post(
        "/v1/analyze", headers=headers(), json={"file_id": "not-a-uuid"}
    )
    assert response.status_code == 422
    assert gateway.calls == []


def test_caller_cannot_supply_authoritative_fields(settings: Settings) -> None:
    api, gateway = client(settings)
    response = api.post(
        "/v1/analyze",
        headers=headers(),
        json={
            "file_id": str(FILE_ID),
            "service_code": "book_binding",
            "page_count": 999,
            "engine_version": "caller-engine",
        },
    )
    assert response.status_code == 422
    assert gateway.calls == []


def test_docs_redoc_and_openapi_are_disabled(settings: Settings) -> None:
    api, _ = client(settings)
    assert api.get("/docs").status_code == 404
    assert api.get("/redoc").status_code == 404
    assert api.get("/openapi.json").status_code == 404


def test_constant_time_helper_uses_exact_match() -> None:
    assert constant_time_secret_matches("same", "same") is True
    assert constant_time_secret_matches("", "same") is False
    assert constant_time_secret_matches("different", "same") is False

