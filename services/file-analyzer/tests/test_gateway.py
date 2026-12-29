from __future__ import annotations

from types import SimpleNamespace
from uuid import UUID
import hashlib

import pytest

from app.models import ClaimContext, ProcessorResult
from app.settings import Settings
from app.supabase_gateway import (
    AnalysisNotEligible,
    GatewayUnavailable,
    SupabaseGateway,
    _error_code,
)


FILE_ID = UUID("00000000-0000-0000-0000-000000000501")
ANALYSIS_ID = UUID("00000000-0000-0000-0000-000000000502")
SUBMISSION_ID = UUID("00000000-0000-0000-0000-000000000503")


class Query:
    def __init__(self, data: object, error: Exception | None = None) -> None:
        self.data = data
        self.error = error

    def execute(self) -> SimpleNamespace:
        if self.error:
            raise self.error
        return SimpleNamespace(data=self.data)


class Client:
    def __init__(self) -> None:
        self.calls: list[tuple[str, dict[str, object]]] = []
        self.responses: dict[str, object] = {}
        self.error: Exception | None = None
        self.errors: dict[str, Exception] = {}
        missing = RuntimeError('synthetic baseline without additive RPC')
        missing.code = 'PGRST202'
        self.errors['claim_next_file_analysis_lane'] = missing
        self.storage = Storage()

    def rpc(self, name: str, parameters: dict[str, object]) -> Query:
        self.calls.append((name, parameters))
        return Query(self.responses.get(name), self.errors.get(name, self.error))


class Bucket:
    def __init__(self, storage: "Storage", name: str) -> None:
        self.storage = storage
        self.name = name

    def download(self, object_path: str) -> bytes:
        self.storage.calls.append((self.name, object_path))
        if self.storage.error:
            raise self.storage.error
        return self.storage.content

    def remove(self, object_paths: list[str]) -> None:
        self.storage.removals.append((self.name, object_paths))
        if self.storage.error:
            raise self.storage.error


class Storage:
    def __init__(self) -> None:
        self.calls: list[tuple[str, str]] = []
        self.removals: list[tuple[str, list[str]]] = []
        self.content = b"%PDF-1.7 private"
        self.error: Exception | None = None

    def from_(self, bucket: str) -> Bucket:
        return Bucket(self, bucket)


def state_data(**changes: object) -> dict[str, object]:
    result: dict[str, object] = {
        "analysis_id": str(ANALYSIS_ID),
        "file_id": str(FILE_ID),
        "service_code": "book_binding",
        "status": "queued",
        "engine_version": None,
        "validated_page_count": 7,
        "total_pages": None,
        "summary": {},
        "error_code": None,
        "error_message": None,
        "started_at": None,
        "completed_at": None,
        "page_analysis_count": 0,
    }
    result.update(changes)
    return result


def claim_data(**changes: object) -> dict[str, object]:
    result: dict[str, object] = {
        "analysis_id": str(ANALYSIS_ID),
        "file_id": str(FILE_ID),
        "submission_id": str(SUBMISSION_ID),
        "service_code": "book_binding",
        "extension": "pdf",
        "mime_type": "application/pdf",
        "page_count": 7,
        "original_bucket": "order-files",
        "original_object_path": "registered/source.pdf",
        "preview_bucket": None,
        "preview_object_path": None,
        "engine_version": "afa-book-binding-test-v1",
        "worker_id": "worker-test",
        "attempt_count": 1,
        "queued_at": "2026-08-29T00:00:00Z",
        "lease_expires_at": "2026-08-29T00:02:00Z",
        "coverage_tiers": None,
    }
    result.update(changes)
    return result


def gateway(settings: Settings) -> tuple[SupabaseGateway, Client]:
    client = Client()
    return SupabaseGateway(settings, client), client  # type: ignore[arg-type]


def test_completion_falls_back_only_on_not_eligible(settings: Settings) -> None:
    instance, client = gateway(settings)
    error = RuntimeError("not eligible")
    error.code = "P0002"  # type: ignore[attr-defined]
    client.errors["complete_registered_customer_file_analysis_attempt"] = error
    client.responses["complete_guest_file_analysis_attempt"] = str(ANALYSIS_ID)
    result = ProcessorResult(total_pages=7, summary={}, page_results=[])
    assert instance.complete_analysis(ANALYSIS_ID, "worker-test", result) == ANALYSIS_ID
    assert [name for name, _ in client.calls] == [
        "complete_registered_customer_file_analysis_attempt",
        "complete_guest_file_analysis_attempt",
    ]
    assert client.calls[0][1] == client.calls[1][1]


def test_completion_does_not_fallback_on_infrastructure_error(settings: Settings) -> None:
    instance, client = gateway(settings)
    client.errors["complete_registered_customer_file_analysis_attempt"] = RuntimeError("unavailable")
    with pytest.raises(GatewayUnavailable):
        instance.complete_analysis(
            ANALYSIS_ID, "worker-test", ProcessorResult(total_pages=7, summary={}, page_results=[])
        )
    assert [name for name, _ in client.calls] == ["complete_registered_customer_file_analysis_attempt"]


@pytest.mark.parametrize("response", [str(FILE_ID), None, {}, "not-a-uuid"])
def test_guest_completion_response_fails_closed(settings: Settings, response: object) -> None:
    instance, client = gateway(settings)
    error = RuntimeError("not eligible")
    error.code = "P0002"  # type: ignore[attr-defined]
    client.errors["complete_registered_customer_file_analysis_attempt"] = error
    client.responses["complete_guest_file_analysis_attempt"] = response
    with pytest.raises(GatewayUnavailable):
        instance.complete_analysis(
            ANALYSIS_ID, "worker-test", ProcessorResult(total_pages=7, summary={}, page_results=[])
        )


def bw_context(**changes: object) -> ClaimContext:
    return ClaimContext.model_validate(
        claim_data(
            service_code="bw_print",
            coverage_tiers=[],
            **changes,
        )
    )


def canonical_data(*, extension: str = "pdf", bucket: str = "order-files", path: str = "registered/source.pdf") -> dict[str, object]:
    return {
        "file_id": str(FILE_ID),
        "extension": extension,
        "canonical_bucket": bucket,
        "canonical_object_path": path,
        "canonical_mime_type": "application/pdf",
        "canonical_sha256_hex": hashlib.sha256(b"%PDF-1.7 private").hexdigest(),
        "canonical_page_count": 7,
    }


def test_queue_uses_exact_approved_rpc(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["queue_registered_customer_file_analysis"] = str(ANALYSIS_ID)
    assert subject.queue_analysis(FILE_ID) == ANALYSIS_ID
    assert client.calls == [
        ("queue_registered_customer_file_analysis", {"p_file_id": str(FILE_ID)})
    ]


def test_queue_falls_back_to_guest_boundary(settings: Settings) -> None:
    subject, client = gateway(settings)
    rejected = RuntimeError("not eligible")
    rejected.code = "P0002"  # type: ignore[attr-defined]
    client.errors["queue_registered_customer_file_analysis"] = rejected
    client.responses["queue_guest_file_analysis"] = str(ANALYSIS_ID)
    assert subject.queue_analysis(FILE_ID) == ANALYSIS_ID
    assert [name for name, _parameters in client.calls] == [
        "queue_registered_customer_file_analysis",
        "queue_guest_file_analysis",
    ]


def test_state_read_uses_exact_approved_rpc(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["get_registered_customer_file_analysis_state"] = state_data()
    assert subject.get_analysis_state(ANALYSIS_ID).validated_page_count == 7
    assert client.calls == [
        (
            "get_registered_customer_file_analysis_state",
            {"p_analysis_id": str(ANALYSIS_ID)},
        )
    ]


def test_state_read_falls_back_to_guest_boundary(settings: Settings) -> None:
    subject, client = gateway(settings)
    rejected = RuntimeError("not eligible")
    rejected.code = "P0002"  # type: ignore[attr-defined]
    client.errors["get_registered_customer_file_analysis_state"] = rejected
    client.responses["get_guest_file_analysis_state"] = state_data()
    assert subject.get_analysis_state(ANALYSIS_ID).status.value == "queued"


def test_claim_next_uses_worker_lease_and_workload_parameters(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["claim_next_registered_customer_file_analysis"] = claim_data()
    context = subject.claim_next_analysis(
        "worker-test", "afa-book-binding-test-v1", "book_binding", 120, 3
    )
    assert context is not None
    assert context.page_count == 7
    assert client.calls == [
        (
            "claim_next_registered_customer_file_analysis",
            {
                "p_worker_id": "worker-test",
                "p_engine_version": "afa-book-binding-test-v1",
                "p_workload_class": "book_binding",
                "p_lease_seconds": 120,
                "p_max_attempts": 3,
            },
        )
    ]


def test_idle_claim_returns_no_context(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["claim_next_registered_customer_file_analysis"] = None
    assert subject.claim_next_analysis(
        "worker-test", "afa-book-binding-test-v1", "document", 120, 3
    ) is None


def test_lane_claim_uses_configurable_immutable_workload_thresholds(
    settings: Settings,
) -> None:
    subject, client = gateway(settings)
    client.responses["claim_next_registered_customer_file_analysis_lane"] = claim_data()
    context = subject.claim_next_analysis(
        "worker-interactive", "afa-book-binding-test-v1", "interactive", 120, 3, 10, 10_485_760
    )
    assert context is not None
    assert client.calls == [
        ('claim_next_file_analysis_lane', {
            'p_worker_id': 'worker-interactive', 'p_engine_version': 'afa-book-binding-test-v1',
            'p_workload_class': 'interactive', 'p_lease_seconds': 120, 'p_max_attempts': 3,
            'p_interactive_max_pages': 10, 'p_interactive_max_bytes': 10_485_760,
        }),
        (
            "claim_next_registered_customer_file_analysis_lane",
            {
                "p_worker_id": "worker-interactive",
                "p_engine_version": "afa-book-binding-test-v1",
                "p_workload_class": "interactive",
                "p_lease_seconds": 120,
                "p_max_attempts": 3,
                "p_interactive_max_pages": 10,
                "p_interactive_max_bytes": 10_485_760,
            },
        )
    ]


def test_idle_registered_lane_claims_guest_work(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["claim_next_registered_customer_file_analysis_lane"] = None
    client.responses["claim_next_guest_file_analysis_lane"] = claim_data(
        original_object_path="walk-in/session/submission/1"
    )
    context = subject.claim_next_analysis(
        "worker-interactive", "afa-book-binding-test-v1", "interactive", 120, 3, 10, 10_485_760
    )
    assert context is not None
    assert context.original_object_path == "walk-in/session/submission/1"
    assert [name for name, _parameters in client.calls] == [
        "claim_next_file_analysis_lane",
        "claim_next_registered_customer_file_analysis_lane",
        "claim_next_guest_file_analysis_lane",
    ]


def test_guest_claim_release_uses_guest_attempt_boundary(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["claim_next_registered_customer_file_analysis_lane"] = None
    client.responses["claim_next_guest_file_analysis_lane"] = claim_data(
        original_object_path="walk-in/session/submission/1"
    )
    client.responses["release_guest_file_analysis_attempt"] = {
        "released": True,
        "canceled_submission_id": None,
    }
    context = subject.claim_next_analysis(
        "worker-interactive", "afa-book-binding-test-v1", "interactive", 120, 3, 10, 10_485_760
    )
    assert context is not None
    assert subject.release_analysis(context.analysis_id, "worker-interactive").released is True
    assert [name for name, _parameters in client.calls] == [
        "claim_next_file_analysis_lane",
        "claim_next_registered_customer_file_analysis_lane",
        "claim_next_guest_file_analysis_lane",
        "release_guest_file_analysis_attempt",
    ]


def test_lease_recovery_and_release_use_only_worker_rpcs(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["renew_registered_customer_file_analysis_lease"] = True
    client.responses["recover_stale_registered_customer_file_analyses"] = {
        "requeued": 1,
        "failed": 0,
        "canceled_submission_ids": [],
    }
    client.responses["release_registered_customer_file_analysis_attempt"] = {
        "released": False,
        "canceled_submission_id": None,
    }
    assert subject.renew_analysis_lease(ANALYSIS_ID, "worker-test", 120) is True
    recovered = subject.recover_stale_analyses(3)
    assert (recovered.requeued, recovered.failed) == (1, 0)
    assert subject.release_analysis(ANALYSIS_ID, "worker-test").released is False
    assert [call[0] for call in client.calls] == [
        "renew_registered_customer_file_analysis_lease",
        "recover_stale_registered_customer_file_analyses",
        "release_registered_customer_file_analysis_attempt",
    ]


def test_completion_uses_exact_rpc_mapping(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["complete_registered_customer_file_analysis_attempt"] = str(ANALYSIS_ID)
    result = ProcessorResult(
        total_pages=7,
        summary={"processor": "book_binding"},
        page_results=[],
    )
    assert subject.complete_analysis(ANALYSIS_ID, "worker-test", result) == ANALYSIS_ID
    assert client.calls == [
        (
            "complete_registered_customer_file_analysis_attempt",
            {
                "p_analysis_id": str(ANALYSIS_ID),
                "p_worker_id": "worker-test",
                "p_total_pages": 7,
                "p_summary": {"processor": "book_binding"},
                "p_page_results": [],
            },
        )
    ]


def test_failure_uses_exact_rpc_mapping(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["fail_registered_customer_file_analysis_attempt"] = str(ANALYSIS_ID)
    assert subject.fail_analysis(ANALYSIS_ID, "worker-test", "bad_content", "Unreadable") == ANALYSIS_ID
    assert client.calls[0][0] == "fail_registered_customer_file_analysis_attempt"
    assert set(client.calls[0][1]) == {
        "p_analysis_id",
        "p_worker_id",
        "p_error_code",
        "p_error_message",
    }


def test_cancellation_signal_and_retirement_use_service_rpcs(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["is_registered_customer_analysis_cancellation_requested"] = True
    client.responses["retire_registered_customer_canceled_analysis"] = str(SUBMISSION_ID)
    assert subject.is_cancellation_requested(ANALYSIS_ID) is True
    assert subject.retire_canceled_analysis(ANALYSIS_ID) == SUBMISSION_ID
    assert client.calls[-2:] == [
        ("is_registered_customer_analysis_cancellation_requested", {"p_analysis_id": str(ANALYSIS_ID)}),
        ("retire_registered_customer_canceled_analysis", {"p_analysis_id": str(ANALYSIS_ID)}),
    ]


def test_canceled_submission_cleanup_rejects_legacy_path_only_objects(settings: Settings) -> None:
    subject, client = gateway(settings)
    client.responses["finalize_registered_customer_active_order_cancellation"] = {
        "cleanup_ready": True,
        "objects": [
            {"bucket": "order-files", "path": "registered/source.pdf"},
            {"bucket": "validation-previews", "path": "registered/preview.pdf"},
        ],
    }
    with pytest.raises(GatewayUnavailable):
        subject.finalize_canceled_submission(SUBMISSION_ID)
    assert client.storage.removals == []
    assert client.calls == [("finalize_registered_customer_active_order_cancellation", {"p_submission_id": str(SUBMISSION_ID)})]


def test_artifact_read_recovers_once_without_replaying_writes(settings, monkeypatch):
    from httpx import RemoteProtocolError

    subject, client = gateway(settings)
    name = "get_registered_customer_canonical_analysis_artifact"
    client.responses[name] = canonical_data()
    calls = []
    original = client.rpc

    def interrupted(operation, parameters):
        calls.append(operation)
        if len(calls) == 1 or operation != name:
            raise RemoteProtocolError("connection closed")
        return original(operation, parameters)

    monkeypatch.setattr(client, "rpc", interrupted)
    assert subject.download_analysis_artifact(bw_context()).source == "validated_original"
    assert calls == [name, name]
    with pytest.raises(GatewayUnavailable):
        subject.queue_analysis(FILE_ID)
    assert calls[2:] == ["queue_registered_customer_file_analysis"]


def test_identity_read_overlaps_cancellation_but_storage_waits(settings, monkeypatch):
    from threading import Event
    from app.models import AnalysisCancelled

    subject, client = gateway(settings)
    client.responses["get_registered_customer_canonical_analysis_artifact"] = canonical_data()
    started, checked = Event(), Event()
    original = subject._artifact_identity

    def identity(context):
        started.set()
        assert checked.wait(2)
        return original(context)

    def cancel():
        assert started.wait(2)
        checked.set()
        raise AnalysisCancelled

    monkeypatch.setattr(subject, "_artifact_identity", identity)
    with pytest.raises(AnalysisCancelled):
        subject.download_analysis_artifact(bw_context(), before_download=cancel)
    assert not client.storage.calls
    artifact = subject.download_analysis_artifact(bw_context(), before_download=lambda: None)
    assert artifact.source == "validated_original"
    assert client.storage.calls == [("order-files", "registered/source.pdf")]


def test_pdf_analysis_downloads_only_the_trusted_private_original(
    settings: Settings,
) -> None:
    subject, client = gateway(settings)
    client.responses["get_registered_customer_canonical_analysis_artifact"] = canonical_data()
    artifact = subject.download_analysis_artifact(bw_context())
    assert artifact.source == "validated_original"
    assert client.storage.calls == [("order-files", "registered/source.pdf")]


def test_docx_analysis_downloads_only_the_trusted_private_preview(
    settings: Settings,
) -> None:
    subject, client = gateway(settings)
    client.responses["get_registered_customer_canonical_analysis_artifact"] = canonical_data(extension="docx", bucket="order-previews", path="registered/preview.pdf")
    artifact = subject.download_analysis_artifact(
        bw_context(
            extension="docx",
            mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            preview_bucket="order-previews",
            preview_object_path="registered/preview.pdf",
        )
    )
    assert artifact.source == "validated_preview"
    assert client.storage.calls == [("order-previews", "registered/preview.pdf")]


def test_canonical_artifact_falls_back_only_on_not_eligible(
    settings: Settings,
) -> None:
    guest_path = "walk-in/session/submission/1"
    subject, client = gateway(settings)
    rejected = RuntimeError("not eligible")
    rejected.code = "P0002"  # type: ignore[attr-defined]
    client.errors["get_registered_customer_canonical_analysis_artifact"] = rejected
    client.responses["get_guest_canonical_analysis_artifact"] = canonical_data(
        path=guest_path
    )

    artifact = subject.download_analysis_artifact(
        bw_context(original_object_path=guest_path)
    )

    expected_parameters = {"p_analysis_id": str(ANALYSIS_ID)}
    assert artifact.source == "validated_original"
    assert client.calls == [
        (
            "get_registered_customer_canonical_analysis_artifact",
            expected_parameters,
        ),
        ("get_guest_canonical_analysis_artifact", expected_parameters),
    ]
    assert client.storage.calls == [("order-files", guest_path)]

    unavailable_subject, unavailable_client = gateway(settings)
    unavailable_client.errors[
        "get_registered_customer_canonical_analysis_artifact"
    ] = RuntimeError("database unavailable")
    unavailable_client.responses[
        "get_guest_canonical_analysis_artifact"
    ] = canonical_data(path=guest_path)
    with pytest.raises(GatewayUnavailable):
        unavailable_subject.download_analysis_artifact(
            bw_context(original_object_path=guest_path)
        )
    assert unavailable_client.calls == [
        (
            "get_registered_customer_canonical_analysis_artifact",
            expected_parameters,
        )
    ]
    assert unavailable_client.storage.calls == []


def test_artifact_download_fails_closed_for_untrusted_shape(
    settings: Settings,
) -> None:
    subject, client = gateway(settings)
    client.responses["get_registered_customer_canonical_analysis_artifact"] = None
    with pytest.raises(AnalysisNotEligible):
        subject.download_analysis_artifact(bw_context(original_object_path=None))
    client.responses["get_registered_customer_canonical_analysis_artifact"] = canonical_data()
    client.storage.content = b"not a pdf"
    with pytest.raises(AnalysisNotEligible):
        subject.download_analysis_artifact(bw_context())


@pytest.mark.parametrize(
    ("method", "response"),
    [
        ("queue", "not-a-uuid"),
        ("state", {"analysis_id": str(ANALYSIS_ID)}),
        ("claim", {"analysis_id": str(ANALYSIS_ID)}),
        ("complete", str(FILE_ID)),
    ],
)
def test_invalid_rpc_responses_fail_closed(
    settings: Settings, method: str, response: object
) -> None:
    subject, client = gateway(settings)
    names = {
        "queue": "queue_registered_customer_file_analysis",
        "state": "get_registered_customer_file_analysis_state",
        "claim": "claim_next_registered_customer_file_analysis",
        "complete": "complete_registered_customer_file_analysis_attempt",
    }
    client.responses[names[method]] = response
    with pytest.raises(GatewayUnavailable):
        if method == "queue":
            subject.queue_analysis(FILE_ID)
        elif method == "state":
            subject.get_analysis_state(ANALYSIS_ID)
        elif method == "claim":
            subject.claim_next_analysis("worker-test", "engine", "book_binding", 120, 3)
        else:
            subject.complete_analysis(
                ANALYSIS_ID,
                "worker-test",
                ProcessorResult(total_pages=1, summary={}, page_results=[]),
            )


def test_database_ineligibility_is_distinct_from_outage(settings: Settings) -> None:
    subject, client = gateway(settings)
    rejected = RuntimeError("safe")
    rejected.code = "P0002"  # type: ignore[attr-defined]
    client.error = rejected
    with pytest.raises(AnalysisNotEligible):
        subject.queue_analysis(FILE_ID)
    client.error = RuntimeError("network unavailable")
    with pytest.raises(GatewayUnavailable):
        subject.queue_analysis(FILE_ID)


def test_error_code_reads_structured_postgrest_errors() -> None:
    assert _error_code(RuntimeError({"code": "P0002"})) == "P0002"


def test_gateway_exposes_no_public_table_or_storage_api(settings: Settings) -> None:
    subject, client = gateway(settings)
    assert not hasattr(subject, "table")
    assert not hasattr(subject, "storage")
    assert hasattr(client, "storage")
