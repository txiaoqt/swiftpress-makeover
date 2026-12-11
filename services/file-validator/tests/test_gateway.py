from __future__ import annotations

from datetime import UTC, datetime
from types import SimpleNamespace
from uuid import UUID

import pytest

from app.models import Completion, ValidationStatus
from app.settings import Settings
from app.supabase_gateway import (
    GatewayUnavailable,
    PreviewState,
    SupabaseGateway,
    _is_not_found,
)


FILE_ID = UUID("00000000-0000-0000-0000-000000000401")


def settings() -> Settings:
    return Settings.model_validate(
        {
            "SUPABASE_URL": "http://127.0.0.1:54321",
            "SUPABASE_SERVICE_ROLE_KEY": "server-only-test-key",
            "SWIFTPRESS_VALIDATOR_SHARED_SECRET": "internal-test-secret",
            "LIBREOFFICE_BINARY": "/usr/bin/libreoffice",
        }
    )


class Query:
    def __init__(self, data=None, error: Exception | None = None) -> None:
        self.data = data
        self.error = error

    def execute(self):
        if self.error:
            raise self.error
        return SimpleNamespace(data=self.data)


class Bucket:
    def __init__(self) -> None:
        self.downloaded: list[str] = []
        self.uploaded: list[dict[str, object]] = []
        self.content = b"private bytes"
        self.download_error: Exception | None = None

    def download(self, path: str) -> bytes:
        self.downloaded.append(path)
        if self.download_error:
            raise self.download_error
        return self.content

    def upload(self, **kwargs):
        self.uploaded.append(kwargs)
        return SimpleNamespace()


class Storage:
    def __init__(self, bucket: Bucket) -> None:
        self.bucket = bucket
        self.names: list[str] = []

    def from_(self, name: str) -> Bucket:
        self.names.append(name)
        return self.bucket


class Client:
    def __init__(self, context_data: dict[str, object]) -> None:
        self.context_data = context_data
        self.rpc_calls: list[tuple[str, dict[str, object]]] = []
        self.rpc_error: Exception | None = None
        self.rpc_errors: dict[str, Exception] = {}
        self.bucket = Bucket()
        self.storage = Storage(self.bucket)

    def rpc(self, name: str, parameters: dict[str, object]) -> Query:
        self.rpc_calls.append((name, parameters))
        if name == "record_tarpaulin_layout_revision":
            data: object = {"version": 2, "superseded_object_path": None}
        else:
            data = self.context_data if name.startswith("get_") else str(FILE_ID)
        return Query(data, self.rpc_errors.get(name, self.rpc_error))


def not_eligible() -> RuntimeError:
    error = RuntimeError("actor boundary rejected")
    error.code = "P0002"  # type: ignore[attr-defined]
    return error


def context_data() -> dict[str, object]:
    return {
        "file_id": str(FILE_ID),
        "submission_id": "00000000-0000-0000-0000-000000000402",
        "service_code": "bw_print",
        "original_file_name": "safe.pdf",
        "mime_type": "application/pdf",
        "extension": "pdf",
        "size_bytes": 13,
        "original_bucket": "order-files",
        "original_object_path": "registered/customer/submission/1",
        "validation_status": "pending",
        "validation_message": None,
        "sha256_hex": None,
        "page_count": None,
        "preview_bucket": None,
        "preview_object_path": None,
        "preview_generated_at": None,
        "maximum_file_size_bytes": 104857600,
        "allowed_extensions": ["pdf", "docx"],
        "allowed_mime_types": [
            "application/pdf",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        ],
    }


def gateway() -> tuple[SupabaseGateway, Client]:
    fake_client = Client(context_data())
    return SupabaseGateway(settings(), fake_client), fake_client  # type: ignore[arg-type]


def test_context_uses_only_approved_rpc_and_parameter() -> None:
    subject, client = gateway()
    context = subject.get_validation_context(FILE_ID)
    assert context.file_id == FILE_ID
    assert client.rpc_calls == [
        ("get_registered_customer_file_validation_context", {"p_file_id": str(FILE_ID)})
    ]


def test_context_falls_back_to_guest_only_on_not_eligible() -> None:
    subject, client = gateway()
    client.rpc_errors["get_registered_customer_file_validation_context"] = not_eligible()
    context = subject.get_validation_context(FILE_ID)
    assert context.file_id == FILE_ID
    assert client.rpc_calls == [
        ("get_registered_customer_file_validation_context", {"p_file_id": str(FILE_ID)}),
        ("get_guest_file_validation_context", {"p_file_id": str(FILE_ID)}),
    ]


def test_context_does_not_fallback_on_infrastructure_error() -> None:
    subject, client = gateway()
    client.rpc_errors["get_registered_customer_file_validation_context"] = RuntimeError(
        "transport unavailable"
    )
    with pytest.raises(GatewayUnavailable):
        subject.get_validation_context(FILE_ID)
    assert [name for name, _parameters in client.rpc_calls] == [
        "get_registered_customer_file_validation_context"
    ]


def test_canonical_state_and_completion_use_server_only_rpcs() -> None:
    subject, client = gateway()
    client.context_data = {
        "file_id": str(FILE_ID),
        "canonical_sha256_hex": "c" * 64,
    }
    assert subject.get_canonical_artifact_state(FILE_ID).canonical_sha256_hex == "c" * 64
    subject.record_canonical_artifact(FILE_ID, "registered/source/1", "d" * 64)
    assert client.rpc_calls == [
        ("get_registered_customer_canonical_artifact_state", {"p_file_id": str(FILE_ID)}),
        ("record_registered_customer_canonical_artifact", {
            "p_file_id": str(FILE_ID),
            "p_expected_original_object_path": "registered/source/1",
            "p_canonical_sha256_hex": "d" * 64,
        }),
    ]


def test_canonical_operations_fall_back_to_guest_rpcs_on_not_eligible() -> None:
    subject, client = gateway()
    client.context_data = {
        "file_id": str(FILE_ID),
        "canonical_sha256_hex": "c" * 64,
    }
    client.rpc_errors["get_registered_customer_canonical_artifact_state"] = not_eligible()
    client.rpc_errors["record_registered_customer_canonical_artifact"] = not_eligible()
    assert subject.get_canonical_artifact_state(FILE_ID).canonical_sha256_hex == "c" * 64
    subject.record_canonical_artifact(FILE_ID, "walk-in/source/1", "d" * 64)
    assert [name for name, _parameters in client.rpc_calls] == [
        "get_registered_customer_canonical_artifact_state",
        "get_guest_canonical_artifact_state",
        "record_registered_customer_canonical_artifact",
        "record_guest_canonical_artifact",
    ]


def test_canonical_state_does_not_fallback_on_infrastructure_error() -> None:
    subject, client = gateway()
    client.rpc_errors["get_registered_customer_canonical_artifact_state"] = RuntimeError(
        "database unavailable"
    )
    with pytest.raises(GatewayUnavailable):
        subject.get_canonical_artifact_state(FILE_ID)
    assert [name for name, _parameters in client.rpc_calls] == [
        "get_registered_customer_canonical_artifact_state"
    ]


def test_revision_completion_uses_trusted_rpc_and_exact_identity() -> None:
    subject, client = gateway()
    order_id = UUID("00000000-0000-0000-0000-000000000403")
    uploaded_by = UUID("00000000-0000-0000-0000-000000000404")
    assert subject.record_tarpaulin_layout_revision(
        order_id=order_id,
        uploaded_by=uploaded_by,
        expected_version=1,
        file_name="revision.png",
        object_path=f"tarpaulin-revisions/{order_id}/revision.png",
        mime_type="image/png",
        size_bytes=4096,
        sha256_hex="d" * 64,
    ) == 2
    assert client.rpc_calls == [("record_tarpaulin_layout_revision", {
        "p_order_id": str(order_id),
        "p_uploaded_by": str(uploaded_by),
        "p_expected_version": 1,
        "p_file_name": "revision.png",
        "p_object_path": f"tarpaulin-revisions/{order_id}/revision.png",
        "p_mime_type": "image/png",
        "p_size_bytes": 4096,
        "p_sha256_hex": "d" * 64,
    })]


def test_invalid_context_fails_closed() -> None:
    subject, client = gateway()
    client.context_data = {"file_id": str(FILE_ID)}
    with pytest.raises(GatewayUnavailable):
        subject.get_validation_context(FILE_ID)


def test_nonpositive_trusted_size_fails_closed() -> None:
    subject, client = gateway()
    client.context_data["size_bytes"] = 0
    with pytest.raises(GatewayUnavailable):
        subject.get_validation_context(FILE_ID)


def test_original_download_uses_trusted_bucket_and_path() -> None:
    subject, client = gateway()
    assert subject.download_original("order-files", "registered/source/1") == b"private bytes"
    assert client.storage.names == ["order-files"]
    assert client.bucket.downloaded == ["registered/source/1"]


def test_preview_not_found_is_distinct_from_infrastructure_failure() -> None:
    subject, client = gateway()
    not_found = RuntimeError("not found")
    not_found.status_code = 404  # type: ignore[attr-defined]
    client.bucket.download_error = not_found
    assert subject.lookup_preview("order-files", "preview.pdf").state is PreviewState.ABSENT
    client.bucket.download_error = RuntimeError("network unavailable")
    with pytest.raises(GatewayUnavailable):
        subject.lookup_preview("order-files", "preview.pdf")


def test_preview_upload_is_pdf_and_never_upserts() -> None:
    subject, client = gateway()
    subject.upload_preview("order-files", "validation-previews/file.pdf", b"pdf")
    assert client.bucket.uploaded == [
        {
            "path": "validation-previews/file.pdf",
            "file": b"pdf",
            "file_options": {"content-type": "application/pdf", "upsert": "false"},
        }
    ]


def test_completion_uses_exact_migration_47_rpc_parameters() -> None:
    subject, client = gateway()
    generated_at = datetime(2026, 8, 12, tzinfo=UTC)
    completion = Completion(
        file_id=FILE_ID,
        expected_original_object_path="registered/source/1",
        validation_status=ValidationStatus.VALID,
        sha256_hex="a" * 64,
        page_count=1,
        preview_bucket="order-files",
        preview_object_path="validation-previews/file.pdf",
        preview_generated_at=generated_at,
    )
    subject.complete_validation(completion)
    name, parameters = client.rpc_calls[0]
    assert name == "complete_registered_customer_file_validation"
    assert set(parameters) == {
        "p_file_id",
        "p_expected_original_object_path",
        "p_validation_status",
        "p_sha256_hex",
        "p_page_count",
        "p_validation_message",
        "p_preview_bucket",
        "p_preview_object_path",
        "p_preview_generated_at",
    }
    assert parameters["p_expected_original_object_path"] == "registered/source/1"


def test_completion_falls_back_to_guest_only_on_not_eligible() -> None:
    subject, client = gateway()
    client.rpc_errors["complete_registered_customer_file_validation"] = not_eligible()
    completion = Completion(
        file_id=FILE_ID,
        expected_original_object_path="walk-in/session/submission/1",
        validation_status=ValidationStatus.VALID,
        sha256_hex="a" * 64,
        page_count=1,
    )
    subject.complete_validation(completion)
    assert [name for name, _parameters in client.rpc_calls] == [
        "complete_registered_customer_file_validation",
        "complete_guest_file_validation",
    ]


def test_completion_does_not_fallback_on_infrastructure_error() -> None:
    subject, client = gateway()
    client.rpc_errors["complete_registered_customer_file_validation"] = RuntimeError(
        "timeout"
    )
    completion = Completion(
        file_id=FILE_ID,
        expected_original_object_path="registered/source/1",
        validation_status=ValidationStatus.VALID,
        sha256_hex="a" * 64,
        page_count=1,
    )
    with pytest.raises(GatewayUnavailable):
        subject.complete_validation(completion)
    assert [name for name, _parameters in client.rpc_calls] == [
        "complete_registered_customer_file_validation"
    ]


def test_gateway_has_no_application_table_api() -> None:
    subject, client = gateway()
    assert not hasattr(subject, "table")
    assert client.rpc_calls == []


def test_tracked_preview_admits_before_storage_and_does_not_assert_finality() -> None:
    client = Client(context_data())
    subject = SupabaseGateway(settings().model_copy(update={"abandoned_draft_write_tracking": True}), client)
    path = f"validation-previews/registered/00000000-0000-0000-0000-000000000402/{FILE_ID}.pdf"
    subject.upload_preview("order-files", path, b"synthetic preview")
    assert client.rpc_calls == [("admit_draft_preview_write", {
        "p_file_id": str(FILE_ID), "p_object_path": path,
    })]
    assert client.bucket.uploaded[0]["path"] == path
    # There is deliberately no RPC marking a signed capability or physical
    # Storage writer excluded merely because upload() returned successfully.


def test_denied_preview_admission_never_reaches_storage() -> None:
    client = Client(context_data())
    client.rpc_errors["admit_draft_preview_write"] = RuntimeError("admission closed")
    subject = SupabaseGateway(settings().model_copy(update={"abandoned_draft_write_tracking": True}), client)
    path = f"validation-previews/registered/00000000-0000-0000-0000-000000000402/{FILE_ID}.pdf"
    with pytest.raises(GatewayUnavailable):
        subject.upload_preview("order-files", path, b"synthetic preview")
    assert client.bucket.uploaded == []


def test_tracked_preview_rejects_unknown_namespace() -> None:
    client = Client(context_data())
    subject = SupabaseGateway(settings().model_copy(update={"abandoned_draft_write_tracking": True}), client)
    with pytest.raises(GatewayUnavailable):
        subject.upload_preview("order-files", "unrelated/customer/file.pdf", b"synthetic preview")
    assert client.rpc_calls == []
    assert client.bucket.uploaded == []


@pytest.mark.parametrize("value", [404, "404", "NoSuchKey", "not_found"])
def test_explicit_not_found_codes_are_recognized(value: object) -> None:
    error = RuntimeError("safe")
    error.code = value  # type: ignore[attr-defined]
    assert _is_not_found(error) is True


@pytest.mark.parametrize("code", ["55P03", "57014"])
def test_only_explicit_database_rollback_is_retryable_admission(code):
    from postgrest.exceptions import APIError
    from app.supabase_gateway import WriterAdmissionBusy
    client = Client(context_data())
    client.rpc_errors["claim_managed_draft_write"] = APIError({"code": code, "message": "synthetic rollback", "details": None, "hint": None})
    subject = SupabaseGateway(settings(), client)
    with pytest.raises(WriterAdmissionBusy):
        subject.claim_managed_write(FILE_ID, "a" * 64)


@pytest.mark.parametrize("code", ["42501", "PT409", "55000", "UNKNOWN"])
def test_authority_and_unknown_claim_errors_are_not_retryable(code):
    from postgrest.exceptions import APIError
    from app.supabase_gateway import WriterAdmissionBusy
    client = Client(context_data())
    client.rpc_errors["claim_managed_draft_write"] = APIError({"code": code, "message": "synthetic failure", "details": None, "hint": None})
    subject = SupabaseGateway(settings(), client)
    with pytest.raises(GatewayUnavailable) as caught:
        subject.claim_managed_write(FILE_ID, "a" * 64)
    assert not isinstance(caught.value, WriterAdmissionBusy)


def test_transport_error_with_code_attribute_does_not_prove_rollback():
    from app.supabase_gateway import WriterAdmissionBusy
    error = RuntimeError("lost acknowledgment")
    error.code = "57014"
    client = Client(context_data())
    client.rpc_errors["claim_managed_draft_write"] = error
    with pytest.raises(GatewayUnavailable) as caught:
        SupabaseGateway(settings(), client).claim_managed_write(FILE_ID, "a" * 64)
    assert not isinstance(caught.value, WriterAdmissionBusy)
