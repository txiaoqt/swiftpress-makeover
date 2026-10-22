from __future__ import annotations

import hashlib
import io
import shutil
import subprocess
from dataclasses import replace
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID, uuid4

import pytest
from docx import Document
from PIL import Image
from pypdf import PdfReader, PdfWriter

from app.docx_preview import (
    GeneratedPreview,
    PreviewContentError,
    PreviewInfrastructureError,
    generate_docx_preview,
)
from app.models import (
    CanonicalArtifactState,
    Completion,
    DetectedFormat,
    ValidateTarpaulinRevisionRequest,
    ValidationContext,
    ValidationStatus,
)
from app.settings import Settings
from app.supabase_gateway import (
    GatewayUnavailable,
    PreviewLookup,
    PreviewState,
)
from app.validator import (
    CORRUPT_MESSAGE,
    FORMAT_MESSAGE,
    PASSWORD_MESSAGE,
    PREVIEW_BUCKET,
    PREVIEW_MESSAGE,
    TARPAULIN_MESSAGE,
    FileValidator,
    detect_format,
    validate_docx_structure,
    validate_pdf,
)


FILE_ID = UUID("00000000-0000-0000-0000-000000000101")
SUBMISSION_ID = UUID("00000000-0000-0000-0000-000000000201")


def pdf_bytes(pages: int = 1, *, encrypted: bool = False) -> bytes:
    writer = PdfWriter()
    for _ in range(pages):
        writer.add_blank_page(width=612, height=792)
    if encrypted:
        writer.encrypt("secret")
    output = io.BytesIO()
    writer.write(output)
    return output.getvalue()


def image_bytes(format_name: str) -> bytes:
    output = io.BytesIO()
    Image.new("RGB", (8, 6), "white").save(output, format=format_name)
    return output.getvalue()


def docx_bytes(*, page_break: bool = False) -> bytes:
    document = Document()
    document.add_paragraph("SwiftPress QA document")
    if page_break:
        document.add_page_break()
        document.add_paragraph("Second printable page")
    output = io.BytesIO()
    document.save(output)
    return output.getvalue()


def settings() -> Settings:
    return Settings.model_validate(
        {
            "SUPABASE_URL": "http://127.0.0.1:54321",
            "SUPABASE_SERVICE_ROLE_KEY": "server-only-test-key",
            "SWIFTPRESS_VALIDATOR_SHARED_SECRET": "internal-test-secret",
            "LIBREOFFICE_BINARY": "/usr/bin/libreoffice",
        }
    )


def context_for(
    content: bytes,
    *,
    service_code: str = "bw_print",
    extension: str = "pdf",
    mime_type: str = "application/pdf",
    status: ValidationStatus = ValidationStatus.PENDING,
) -> ValidationContext:
    allowed = {
        "bw_print": (["pdf", "docx"], ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]),
        "colored_print": (["pdf", "docx"], ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]),
        "book_binding": (["pdf", "docx"], ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]),
        "photo_print": (["jpg", "jpeg", "png"], ["image/jpeg", "image/png"]),
        "tarpaulin_printing": (["pdf", "docx", "png", "jpg", "jpeg"], ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "image/png", "image/jpeg"]),
    }
    extensions, mimes = allowed[service_code]
    return ValidationContext(
        file_id=FILE_ID,
        submission_id=SUBMISSION_ID,
        service_code=service_code,
        original_file_name=f"customer.{extension}",
        mime_type=mime_type,
        extension=extension,
        size_bytes=len(content),
        original_bucket="order-files",
        original_object_path="registered/customer/submission/1",
        validation_status=status,
        validation_message="A safe prior result." if status is ValidationStatus.INVALID else None,
        sha256_hex=None,
        page_count=None,
        preview_bucket=None,
        preview_object_path=None,
        preview_generated_at=None,
        maximum_file_size_bytes=104_857_600,
        allowed_extensions=extensions,
        allowed_mime_types=mimes,
    )


class FakeGateway:
    def __init__(self, context: ValidationContext, content: bytes) -> None:
        self.context = context
        self.content = content
        self.downloads: list[tuple[str, str]] = []
        self.preview_lookups: list[tuple[str, str]] = []
        self.uploads: list[tuple[str, str, bytes]] = []
        self.completions: list[Completion] = []
        self.canonical_completions: list[tuple[UUID, str, str]] = []
        self.revision_completions: list[dict[str, object]] = []
        self.canonical_sha256_hex = (
            hashlib.sha256(content).hexdigest()
            if context.validation_status is ValidationStatus.VALID
            else None
        )
        self.preview = PreviewLookup(PreviewState.ABSENT)
        self.context_error = False
        self.download_error = False
        self.upload_error = False
        self.completion_error = False
        self.canonical_completion_error = False

    def get_validation_context(self, file_id: UUID) -> ValidationContext:
        if self.context_error:
            raise GatewayUnavailable("unavailable")
        return self.context

    def download_original(self, bucket: str, object_path: str) -> bytes:
        self.downloads.append((bucket, object_path))
        if self.download_error:
            raise GatewayUnavailable("unavailable")
        return self.content

    def lookup_preview(self, bucket: str, object_path: str) -> PreviewLookup:
        self.preview_lookups.append((bucket, object_path))
        return self.preview

    def upload_preview(self, bucket: str, object_path: str, content: bytes) -> None:
        if self.upload_error:
            raise GatewayUnavailable("unavailable")
        self.uploads.append((bucket, object_path, content))

    def complete_validation(self, completion: Completion) -> None:
        self.completions.append(completion)
        if self.completion_error:
            raise GatewayUnavailable("unavailable")

    def get_canonical_artifact_state(self, file_id: UUID) -> CanonicalArtifactState:
        return CanonicalArtifactState(
            file_id=file_id,
            canonical_sha256_hex=self.canonical_sha256_hex,
        )

    def record_canonical_artifact(
        self, file_id: UUID, path: str, sha256_hex: str
    ) -> None:
        if self.canonical_completion_error:
            raise GatewayUnavailable("unavailable")
        self.canonical_sha256_hex = sha256_hex
        self.canonical_completions.append((file_id, path, sha256_hex))

    def record_tarpaulin_layout_revision(self, **values: object) -> int:
        if self.completion_error:
            raise GatewayUnavailable("unavailable")
        self.revision_completions.append(values)
        return int(values["expected_version"]) + 1


def run_validator(gateway: FakeGateway):
    return FileValidator(gateway, settings()).validate(FILE_ID)


def revision_request(content: bytes, **updates: object) -> ValidateTarpaulinRevisionRequest:
    values: dict[str, object] = {
        "order_id": UUID("00000000-0000-0000-0000-000000000301"),
        "uploaded_by": UUID("00000000-0000-0000-0000-000000000302"),
        "expected_version": 1,
        "file_name": "staff-revision.pdf",
        "object_path": "tarpaulin-revisions/order/revision.pdf",
        "mime_type": "application/pdf",
        "size_bytes": len(content),
    }
    values.update(updates)
    return ValidateTarpaulinRevisionRequest.model_validate(values)


def test_tarpaulin_revision_records_only_valid_single_design_with_hash() -> None:
    content = pdf_bytes()
    gateway = FakeGateway(context_for(content), content)
    response = FileValidator(gateway, settings()).validate_tarpaulin_revision(
        revision_request(content)
    )
    assert response.status == "valid"
    assert response.version == 2
    assert gateway.revision_completions == [{
        "order_id": UUID("00000000-0000-0000-0000-000000000301"),
        "uploaded_by": UUID("00000000-0000-0000-0000-000000000302"),
        "expected_version": 1,
        "file_name": "staff-revision.pdf",
        "object_path": "tarpaulin-revisions/order/revision.pdf",
        "mime_type": "application/pdf",
        "size_bytes": len(content),
        "sha256_hex": hashlib.sha256(content).hexdigest(),
    }]


@pytest.mark.parametrize(
    ("content", "updates"),
    [
        (pdf_bytes(2), {}),
        (image_bytes("PNG"), {"mime_type": "application/pdf"}),
    ],
)
def test_tarpaulin_revision_rejects_multiple_pages_or_mismatched_format(
    content: bytes, updates: dict[str, object]
) -> None:
    gateway = FakeGateway(context_for(content), content)
    response = FileValidator(gateway, settings()).validate_tarpaulin_revision(
        revision_request(content, **updates)
    )
    assert response.status == "invalid"
    assert gateway.revision_completions == []


def test_tarpaulin_revision_size_race_remains_retryable() -> None:
    content = image_bytes("PNG")
    gateway = FakeGateway(context_for(content), content)
    response = FileValidator(gateway, settings()).validate_tarpaulin_revision(
        revision_request(
            content,
            mime_type="image/png",
            file_name="revision.png",
            size_bytes=len(content) + 1,
        )
    )
    assert response.status == "pending"
    assert response.retryable is True
    assert gateway.revision_completions == []


def test_already_valid_short_circuits_without_download() -> None:
    content = pdf_bytes()
    gateway = FakeGateway(
        context_for(content, status=ValidationStatus.VALID), content
    )
    assert run_validator(gateway).status is ValidationStatus.VALID
    assert gateway.downloads == []


def test_already_invalid_short_circuits_without_download() -> None:
    content = pdf_bytes()
    gateway = FakeGateway(
        context_for(content, status=ValidationStatus.INVALID), content
    )
    response = run_validator(gateway)
    assert response.status is ValidationStatus.INVALID
    assert response.message == "A safe prior result."
    assert gateway.downloads == []


def test_safe_unlocked_valid_pdf_backfills_only_canonical_identity() -> None:
    content = pdf_bytes()
    context = context_for(content, status=ValidationStatus.VALID).model_copy(
        update={"sha256_hex": hashlib.sha256(content).hexdigest(), "page_count": 1}
    )
    gateway = FakeGateway(context, content)
    gateway.canonical_sha256_hex = None
    assert run_validator(gateway).status is ValidationStatus.VALID
    assert gateway.completions == []
    assert gateway.canonical_completions[0][2] == hashlib.sha256(content).hexdigest()


def test_dependency_failure_remains_pending() -> None:
    content = pdf_bytes()
    gateway = FakeGateway(context_for(content), content)
    gateway.download_error = True
    response = run_validator(gateway)
    assert response.status is ValidationStatus.PENDING
    assert response.retryable is True
    assert gateway.completions == []


def test_valid_pdf_records_hash_pages_and_original_identity() -> None:
    content = pdf_bytes(2)
    gateway = FakeGateway(context_for(content), content)
    response = run_validator(gateway)
    completion = gateway.completions[0]
    assert response.status is ValidationStatus.VALID
    assert completion.sha256_hex == hashlib.sha256(content).hexdigest()
    assert completion.page_count == 2
    assert completion.expected_original_object_path == gateway.context.original_object_path
    assert completion.preview_object_path is None
    assert gateway.canonical_completions == [
        (FILE_ID, gateway.context.original_object_path, completion.sha256_hex)
    ]


@pytest.mark.parametrize(
    ("content", "expected_message"),
    [(b"%PDF-not-a-pdf", CORRUPT_MESSAGE), (pdf_bytes(encrypted=True), PASSWORD_MESSAGE)],
)
def test_unreadable_and_encrypted_pdf_are_invalid(
    content: bytes, expected_message: str
) -> None:
    gateway = FakeGateway(context_for(content), content)
    response = run_validator(gateway)
    assert response.status is ValidationStatus.INVALID
    assert response.message == expected_message
    assert gateway.completions[0].sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.completions[0].page_count is None


@pytest.mark.parametrize(
    ("format_name", "extension", "mime_type", "detected"),
    [
        ("JPEG", "jpg", "image/jpeg", DetectedFormat.JPEG),
        ("PNG", "png", "image/png", DetectedFormat.PNG),
    ],
)
def test_valid_images_decode_as_one_page(
    format_name: str,
    extension: str,
    mime_type: str,
    detected: DetectedFormat,
) -> None:
    content = image_bytes(format_name)
    assert detect_format(content) is detected
    gateway = FakeGateway(
        context_for(
            content,
            service_code="photo_print",
            extension=extension,
            mime_type=mime_type,
        ),
        content,
    )
    assert run_validator(gateway).status is ValidationStatus.VALID
    assert gateway.completions[0].page_count == 1
    assert gateway.uploads == []
    assert gateway.canonical_completions == []


def test_already_valid_non_tarpaulin_image_does_not_require_canonicalization() -> None:
    content = image_bytes("JPEG")
    gateway = FakeGateway(
        context_for(
            content,
            service_code="photo_print",
            extension="jpg",
            mime_type="image/jpeg",
            status=ValidationStatus.VALID,
        ),
        content,
    )
    gateway.canonical_sha256_hex = None

    response = run_validator(gateway)

    assert response.status is ValidationStatus.VALID
    assert gateway.downloads == []
    assert gateway.canonical_completions == []


@pytest.mark.parametrize(
    ("format_name", "extension", "mime_type"),
    [
        ("PNG", "png", "image/png"),
        ("JPEG", "jpg", "image/jpeg"),
        ("JPEG", "jpeg", "image/jpeg"),
    ],
)
def test_fresh_tarpaulin_images_record_validated_original_as_canonical(
    format_name: str,
    extension: str,
    mime_type: str,
) -> None:
    content = image_bytes(format_name)
    gateway = FakeGateway(
        context_for(
            content,
            service_code="tarpaulin_printing",
            extension=extension,
            mime_type=mime_type,
        ),
        content,
    )

    response = run_validator(gateway)
    expected_sha256 = hashlib.sha256(content).hexdigest()

    assert response.status is ValidationStatus.VALID
    assert gateway.completions[0].page_count == 1
    assert gateway.completions[0].sha256_hex == expected_sha256
    assert gateway.canonical_completions == [
        (FILE_ID, gateway.context.original_object_path, expected_sha256)
    ]


@pytest.mark.parametrize(
    ("format_name", "extension", "mime_type"),
    [
        ("PNG", "png", "image/png"),
        ("JPEG", "jpg", "image/jpeg"),
        ("JPEG", "jpeg", "image/jpeg"),
    ],
)
def test_valid_tarpaulin_images_backfill_missing_canonical_identity(
    format_name: str,
    extension: str,
    mime_type: str,
) -> None:
    content = image_bytes(format_name)
    expected_sha256 = hashlib.sha256(content).hexdigest()
    context = context_for(
        content,
        service_code="tarpaulin_printing",
        extension=extension,
        mime_type=mime_type,
        status=ValidationStatus.VALID,
    ).model_copy(
        update={"sha256_hex": expected_sha256, "page_count": 1}
    )
    gateway = FakeGateway(context, content)
    gateway.canonical_sha256_hex = None

    response = run_validator(gateway)

    assert response.status is ValidationStatus.VALID
    assert gateway.downloads == [
        (context.original_bucket, context.original_object_path)
    ]
    assert gateway.completions == []
    assert gateway.canonical_completions == [
        (FILE_ID, context.original_object_path, expected_sha256)
    ]


def test_tarpaulin_image_canonical_completion_failure_remains_pending() -> None:
    content = image_bytes("JPEG")
    gateway = FakeGateway(
        context_for(
            content,
            service_code="tarpaulin_printing",
            extension="jpg",
            mime_type="image/jpeg",
        ),
        content,
    )
    gateway.canonical_completion_error = True

    response = run_validator(gateway)

    assert response.status is ValidationStatus.PENDING
    assert response.retryable is True
    assert gateway.canonical_completions == []


def test_tarpaulin_image_backfill_rejects_changed_storage_bytes() -> None:
    original = image_bytes("JPEG")
    changed = image_bytes("PNG")
    context = context_for(
        original,
        service_code="tarpaulin_printing",
        extension="jpg",
        mime_type="image/jpeg",
        status=ValidationStatus.VALID,
    ).model_copy(
        update={
            "sha256_hex": hashlib.sha256(original).hexdigest(),
            "page_count": 1,
            "size_bytes": len(changed),
        }
    )
    gateway = FakeGateway(context, changed)
    gateway.canonical_sha256_hex = None

    response = run_validator(gateway)

    assert response.status is ValidationStatus.PENDING
    assert response.retryable is True
    assert gateway.canonical_completions == []


def test_corrupt_image_is_invalid() -> None:
    content = b"\x89PNG\r\n\x1a\ncorrupt"
    gateway = FakeGateway(
        context_for(content, service_code="photo_print", extension="png", mime_type="image/png"),
        content,
    )
    assert run_validator(gateway).message == CORRUPT_MESSAGE


@pytest.mark.parametrize(
    "context_update",
    [
        {"mime_type": "image/png"},
        {"extension": "png"},
        {"allowed_mime_types": ["image/png"]},
        {"allowed_extensions": ["png"]},
    ],
)
def test_persisted_or_allowed_format_mismatch_is_invalid(
    context_update: dict[str, object]
) -> None:
    content = image_bytes("JPEG")
    context = context_for(
        content, service_code="photo_print", extension="jpg", mime_type="image/jpeg"
    ).model_copy(update=context_update)
    gateway = FakeGateway(context, content)
    response = run_validator(gateway)
    assert response.status is ValidationStatus.INVALID
    assert response.message == FORMAT_MESSAGE


def test_disallowed_actual_format_is_invalid() -> None:
    content = image_bytes("PNG")
    gateway = FakeGateway(context_for(content), content)
    assert run_validator(gateway).message == FORMAT_MESSAGE


def test_positive_registered_size_with_zero_downloaded_bytes_remains_pending() -> None:
    registered_content = pdf_bytes()
    gateway = FakeGateway(context_for(registered_content), b"")
    response = run_validator(gateway)
    assert response.status is ValidationStatus.PENDING
    assert response.retryable is True
    assert gateway.completions == []


def test_registered_downloaded_size_mismatch_remains_pending() -> None:
    content = pdf_bytes()
    context = context_for(content).model_copy(update={"size_bytes": len(content) + 1})
    gateway = FakeGateway(context, content)
    assert run_validator(gateway).status is ValidationStatus.PENDING
    assert gateway.completions == []


def test_maximum_size_rejection_is_invalid() -> None:
    content = pdf_bytes()
    context = context_for(content).model_copy(
        update={"maximum_file_size_bytes": len(content) - 1}
    )
    gateway = FakeGateway(context, content)
    assert run_validator(gateway).status is ValidationStatus.INVALID
    assert gateway.completions[0].sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.completions[0].page_count is None


def test_valid_and_corrupt_docx_structure() -> None:
    assert validate_docx_structure(docx_bytes()).status is ValidationStatus.VALID
    assert validate_docx_structure(b"PK\x03\x04bad").status is ValidationStatus.INVALID


def test_successful_docx_conversion_uploads_deterministic_private_preview(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    content = docx_bytes()
    preview = pdf_bytes(2)
    monkeypatch.setattr(
        "app.validator.generate_docx_preview", lambda *_args, **_kwargs: GeneratedPreview(preview)
    )
    context = context_for(
        content,
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)
    response = run_validator(gateway)
    expected_path = f"validation-previews/registered/{SUBMISSION_ID}/{FILE_ID}.pdf"
    assert response.status is ValidationStatus.VALID
    assert gateway.uploads == [(PREVIEW_BUCKET, expected_path, preview)]
    completion = gateway.completions[0]
    assert completion.preview_object_path == expected_path
    assert completion.page_count == 2
    assert completion.sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.canonical_completions[0][2] == hashlib.sha256(preview).hexdigest()
    assert gateway.canonical_completions[0][2] != completion.sha256_hex
    assert gateway.downloads == [("order-files", context.original_object_path)]


def test_managed_preview_remains_pending_after_feature_rollback() -> None:
    content = docx_bytes()
    context = context_for(content, extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document").model_copy(
            update={"original_object_path": f"registered/{uuid4()}/{SUBMISSION_ID}/1/{uuid4()}"})
    gateway = FakeGateway(context, content)
    result = FileValidator(gateway, settings())._process_docx(context, content, hashlib.sha256(content).hexdigest())
    assert result.status is ValidationStatus.PENDING
    assert gateway.preview_lookups == [] and gateway.uploads == []


def test_managed_preview_recovery_uses_durable_physical_mapping() -> None:
    content = docx_bytes()
    context = context_for(content, extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document").model_copy(
            update={"original_object_path": f"registered/{uuid4()}/{SUBMISSION_ID}/1/{uuid4()}"})
    path = f"validation-previews/registered/{SUBMISSION_ID}/{FILE_ID}/{uuid4()}.pdf"
    class ManagedGateway(FakeGateway):
        def find_managed_preview(self, file_id): return path
    gateway = ManagedGateway(context, content)
    gateway.preview = PreviewLookup(PreviewState.PRESENT, pdf_bytes())
    configured = settings().model_copy(update={"exclusive_draft_writer_enabled": True})
    result = FileValidator(gateway, configured)._process_docx(context, content, hashlib.sha256(content).hexdigest())
    assert result.status is ValidationStatus.VALID and result.preview_object_path == path
    assert gateway.preview_lookups == [(PREVIEW_BUCKET, path)] and gateway.uploads == []


@pytest.mark.parametrize('wrong_part', ['submission', 'file', 'legacy'])
def test_managed_preview_recovery_rejects_cross_context_before_download(wrong_part) -> None:
    content = docx_bytes()
    context = context_for(content, extension='docx',
        mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document').model_copy(
            update={'original_object_path': f'registered/{uuid4()}/{SUBMISSION_ID}/1/{uuid4()}'})
    path = (f'validation-previews/registered/{uuid4() if wrong_part == "submission" else SUBMISSION_ID}/'
        f'{uuid4() if wrong_part == "file" else FILE_ID}/{uuid4()}.pdf')
    if wrong_part == 'legacy':
        path = f'validation-previews/registered/{SUBMISSION_ID}/{FILE_ID}.pdf'
    class ManagedGateway(FakeGateway):
        def find_managed_preview(self, file_id): return path
    gateway = ManagedGateway(context, content)
    configured = settings().model_copy(update={'exclusive_draft_writer_enabled': True})
    result = FileValidator(gateway, configured)._process_docx(context, content, hashlib.sha256(content).hexdigest())
    assert result.status is ValidationStatus.PENDING
    assert gateway.preview_lookups == [] and gateway.uploads == []


def test_uncertain_managed_preview_never_falls_back_to_legacy(monkeypatch: pytest.MonkeyPatch) -> None:
    content = docx_bytes()
    context = context_for(content, extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document").model_copy(
            update={"original_object_path": f"registered/{uuid4()}/{SUBMISSION_ID}/1/{uuid4()}"})
    class ManagedGateway(FakeGateway):
        def find_managed_preview(self, file_id): return None
        def upload_managed_preview(self, file_id, content): raise GatewayUnavailable("Uncertain")
    gateway = ManagedGateway(context, content)
    monkeypatch.setattr("app.validator.generate_docx_preview", lambda *_args: GeneratedPreview(pdf_bytes()))
    configured = settings().model_copy(update={"exclusive_draft_writer_enabled": True})
    result = FileValidator(gateway, configured)._process_docx(context, content, hashlib.sha256(content).hexdigest())
    assert result.status is ValidationStatus.PENDING
    assert gateway.preview_lookups == [] and gateway.uploads == []


def test_existing_readable_preview_is_reused_without_overwrite() -> None:
    content = docx_bytes()
    context = context_for(
        content,
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)
    gateway.preview = PreviewLookup(PreviewState.PRESENT, pdf_bytes())
    assert run_validator(gateway).status is ValidationStatus.VALID
    assert gateway.uploads == []


def test_unexpected_existing_preview_remains_pending() -> None:
    content = docx_bytes()
    context = context_for(
        content,
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)
    gateway.preview = PreviewLookup(PreviewState.PRESENT, b"not a pdf")
    assert run_validator(gateway).status is ValidationStatus.PENDING
    assert gateway.completions == []


@pytest.mark.parametrize(
    ("error", "expected_status", "expected_message"),
    [
        (PreviewInfrastructureError("missing"), ValidationStatus.PENDING, None),
        (PreviewContentError("content"), ValidationStatus.INVALID, PREVIEW_MESSAGE),
    ],
)
def test_docx_conversion_failure_classification(
    monkeypatch: pytest.MonkeyPatch,
    error: Exception,
    expected_status: ValidationStatus,
    expected_message: str | None,
) -> None:
    content = docx_bytes()
    context = context_for(
        content,
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)

    def fail(*_args, **_kwargs):
        raise error

    monkeypatch.setattr("app.validator.generate_docx_preview", fail)
    response = run_validator(gateway)
    assert response.status is expected_status
    if expected_message:
        assert response.message == expected_message


def test_generated_unreadable_pdf_is_invalid(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    content = docx_bytes()
    context = context_for(
        content,
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)
    monkeypatch.setattr(
        "app.validator.generate_docx_preview",
        lambda *_args, **_kwargs: GeneratedPreview(b"not a pdf"),
    )
    assert run_validator(gateway).message == PREVIEW_MESSAGE
    assert gateway.completions[0].sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.completions[0].page_count is None
    assert gateway.uploads == []


@pytest.mark.parametrize("pages", [2, 3])
def test_multi_page_tarpaulin_pdf_is_invalid(pages: int) -> None:
    content = pdf_bytes(pages)
    gateway = FakeGateway(
        context_for(content, service_code="tarpaulin_printing"), content
    )
    assert run_validator(gateway).message == TARPAULIN_MESSAGE
    assert gateway.completions[0].sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.completions[0].page_count == pages


def test_one_page_tarpaulin_pdf_is_valid() -> None:
    content = pdf_bytes()
    gateway = FakeGateway(
        context_for(content, service_code="tarpaulin_printing"), content
    )
    assert run_validator(gateway).status is ValidationStatus.VALID


def test_multi_page_tarpaulin_docx_is_invalid(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    content = docx_bytes(page_break=True)
    context = context_for(
        content,
        service_code="tarpaulin_printing",
        extension="docx",
        mime_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    )
    gateway = FakeGateway(context, content)
    monkeypatch.setattr(
        "app.validator.generate_docx_preview",
        lambda *_args, **_kwargs: GeneratedPreview(pdf_bytes(2)),
    )
    assert run_validator(gateway).message == TARPAULIN_MESSAGE
    assert gateway.uploads == []
    assert gateway.completions[0].sha256_hex == hashlib.sha256(content).hexdigest()
    assert gateway.completions[0].page_count == 2


@pytest.mark.parametrize("terminal", [ValidationStatus.VALID, ValidationStatus.INVALID])
def test_completion_race_rereads_terminal_result(terminal: ValidationStatus) -> None:
    content = pdf_bytes()
    gateway = FakeGateway(context_for(content), content)
    gateway.completion_error = True
    original_complete = gateway.complete_validation

    def race(completion: Completion) -> None:
        gateway.context = gateway.context.model_copy(
            update={
                "validation_status": terminal,
                "validation_message": "Safe race result." if terminal is ValidationStatus.INVALID else None,
            }
        )
        original_complete(completion)

    gateway.complete_validation = race  # type: ignore[method-assign]
    expected = (
        ValidationStatus.PENDING
        if terminal is ValidationStatus.VALID
        else ValidationStatus.INVALID
    )
    assert run_validator(gateway).status is expected


def test_libreoffice_missing_and_timeout_are_infrastructure_failures(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    content = docx_bytes()

    def missing(*_args, **_kwargs):
        raise FileNotFoundError

    monkeypatch.setattr(subprocess, "run", missing)
    with pytest.raises(PreviewInfrastructureError):
        generate_docx_preview(content, "/missing/libreoffice")

    def timeout(*_args, **_kwargs):
        raise subprocess.TimeoutExpired(cmd=["libreoffice"], timeout=1)

    monkeypatch.setattr(subprocess, "run", timeout)
    with pytest.raises(PreviewInfrastructureError):
        generate_docx_preview(content, "/usr/bin/libreoffice", timeout_seconds=1)


def test_libreoffice_nonzero_exit_is_an_infrastructure_failure(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        subprocess, "run", lambda *_args, **_kwargs: SimpleNamespace(returncode=1)
    )
    with pytest.raises(PreviewInfrastructureError):
        generate_docx_preview(docx_bytes(), "/usr/bin/libreoffice")


def test_libreoffice_zero_exit_without_preview_is_a_content_failure(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        subprocess, "run", lambda *_args, **_kwargs: SimpleNamespace(returncode=0)
    )
    with pytest.raises(PreviewContentError):
        generate_docx_preview(docx_bytes(), "/usr/bin/libreoffice")


def test_libreoffice_child_environment_excludes_validator_secrets(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    captured: dict[str, object] = {}

    def successful_conversion(arguments: list[str], **kwargs: object) -> SimpleNamespace:
        captured.update(kwargs)
        output_directory = arguments[arguments.index("--outdir") + 1]
        (Path(output_directory) / "source.pdf").write_bytes(pdf_bytes())
        return SimpleNamespace(returncode=0)

    monkeypatch.setattr(subprocess, "run", successful_conversion)
    generate_docx_preview(docx_bytes(), "/usr/bin/libreoffice")
    environment = captured["env"]
    assert isinstance(environment, dict)
    assert environment["HOME"] != ""
    assert environment["TMPDIR"] != ""
    assert "SUPABASE_SERVICE_ROLE_KEY" not in environment
    assert "SWIFTPRESS_VALIDATOR_SHARED_SECRET" not in environment
    assert "SUPABASE_URL" not in environment


def test_real_libreoffice_generates_readable_single_and_multi_page_pdfs() -> None:
    libreoffice = shutil.which("libreoffice")
    assert libreoffice is not None, "Docker image must contain LibreOffice"
    one_page = generate_docx_preview(docx_bytes(), libreoffice)
    two_page = generate_docx_preview(docx_bytes(page_break=True), libreoffice)
    assert len(PdfReader(io.BytesIO(one_page.content)).pages) == 1
    assert len(PdfReader(io.BytesIO(two_page.content)).pages) >= 2
