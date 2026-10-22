from __future__ import annotations

import hashlib
import io
import warnings
import zipfile
from datetime import UTC, datetime
from typing import Final
from uuid import UUID

from docx import Document
from PIL import Image
from pypdf import PdfReader

from .docx_preview import (
    PreviewContentError,
    PreviewInfrastructureError,
    generate_docx_preview,
)
from .models import (
    Completion,
    ContentResult,
    DetectedFormat,
    ValidateResponse,
    ValidationContext,
    ValidationStatus,
    ValidateTarpaulinRevisionRequest,
    ValidateTarpaulinRevisionResponse,
)
from .settings import Settings
from .managed_preview import managed_preview_matches
from .supabase_gateway import (
    GatewayUnavailable,
    PreviewState,
    PreviewLookup,
    SupabaseGateway,
)


FORMAT_MESSAGE: Final = (
    "This file does not match a supported format for the selected service."
)
READ_MESSAGE: Final = "SwiftPress could not read this file."
CORRUPT_MESSAGE: Final = "This file appears to be corrupted or unreadable."
PASSWORD_MESSAGE: Final = "Password-protected files are not supported."
PREVIEW_MESSAGE: Final = (
    "SwiftPress could not generate a readable preview for this file."
)
TARPAULIN_MESSAGE: Final = (
    "Tarpaulin files must contain exactly one printable page or design."
)
PENDING_MESSAGE: Final = (
    "SwiftPress could not safely finish validation right now. Please try again."
)

PREVIEW_BUCKET: Final = "order-files"
MAX_DOCX_UNCOMPRESSED_BYTES: Final = 512 * 1024 * 1024

SERVICE_FORMATS: Final[dict[str, frozenset[DetectedFormat]]] = {
    "bw_print": frozenset({DetectedFormat.PDF, DetectedFormat.DOCX}),
    "colored_print": frozenset({DetectedFormat.PDF, DetectedFormat.DOCX}),
    "book_binding": frozenset({DetectedFormat.PDF, DetectedFormat.DOCX}),
    "photo_print": frozenset({DetectedFormat.JPEG, DetectedFormat.PNG}),
    "tarpaulin_printing": frozenset(
        {
            DetectedFormat.PDF,
            DetectedFormat.DOCX,
            DetectedFormat.JPEG,
            DetectedFormat.PNG,
        }
    ),
}

FORMAT_MIME: Final[dict[DetectedFormat, str]] = {
    DetectedFormat.PDF: "application/pdf",
    DetectedFormat.DOCX: (
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    ),
    DetectedFormat.JPEG: "image/jpeg",
    DetectedFormat.PNG: "image/png",
}

FORMAT_EXTENSIONS: Final[dict[DetectedFormat, frozenset[str]]] = {
    DetectedFormat.PDF: frozenset({"pdf"}),
    DetectedFormat.DOCX: frozenset({"docx"}),
    DetectedFormat.JPEG: frozenset({"jpg", "jpeg"}),
    DetectedFormat.PNG: frozenset({"png"}),
}


def detect_format(content: bytes) -> DetectedFormat | None:
    if b"%PDF-" in content[:1024]:
        return DetectedFormat.PDF
    if content.startswith(b"\x89PNG\r\n\x1a\n"):
        return DetectedFormat.PNG
    if content.startswith(b"\xff\xd8\xff"):
        return DetectedFormat.JPEG
    if content.startswith((b"PK\x03\x04", b"PK\x05\x06", b"PK\x07\x08")):
        return DetectedFormat.DOCX
    if content.startswith(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"):
        # Encrypted OOXML packages use the legacy compound-file wrapper.
        return DetectedFormat.DOCX
    return None


def validate_pdf(content: bytes) -> ContentResult:
    try:
        reader = PdfReader(io.BytesIO(content), strict=True)
        if reader.is_encrypted:
            return ContentResult(
                status=ValidationStatus.INVALID,
                message=PASSWORD_MESSAGE,
                detected_format=DetectedFormat.PDF,
            )
        page_count = len(reader.pages)
    except Exception:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=DetectedFormat.PDF,
        )
    if page_count <= 0:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=DetectedFormat.PDF,
        )
    return ContentResult(
        status=ValidationStatus.VALID,
        detected_format=DetectedFormat.PDF,
        page_count=page_count,
    )


def validate_image(content: bytes, detected_format: DetectedFormat) -> ContentResult:
    expected_pillow_format = "JPEG" if detected_format is DetectedFormat.JPEG else "PNG"
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(content)) as image:
                if image.format != expected_pillow_format:
                    raise ValueError("image signature and decoder disagree")
                image.verify()
            with Image.open(io.BytesIO(content)) as image:
                if image.format != expected_pillow_format:
                    raise ValueError("image signature and decoder disagree")
                image.load()
                width, height = image.size
    except Exception:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=detected_format,
        )
    if width <= 0 or height <= 0:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=detected_format,
        )
    return ContentResult(
        status=ValidationStatus.VALID,
        detected_format=detected_format,
        page_count=1,
    )


def validate_docx_structure(content: bytes) -> ContentResult:
    if content.startswith(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"):
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=PASSWORD_MESSAGE,
            detected_format=DetectedFormat.DOCX,
        )
    try:
        with zipfile.ZipFile(io.BytesIO(content)) as package:
            members = package.infolist()
            names = {member.filename for member in members}
            required = {"[Content_Types].xml", "_rels/.rels", "word/document.xml"}
            if not required.issubset(names):
                raise ValueError("required OOXML members are missing")
            if any(member.flag_bits & 0x1 for member in members):
                return ContentResult(
                    status=ValidationStatus.INVALID,
                    message=PASSWORD_MESSAGE,
                    detected_format=DetectedFormat.DOCX,
                )
            if sum(member.file_size for member in members) > MAX_DOCX_UNCOMPRESSED_BYTES:
                raise ValueError("OOXML package is too large after decompression")
            if package.testzip() is not None:
                raise ValueError("OOXML package CRC failed")
        Document(io.BytesIO(content))
    except (zipfile.BadZipFile, KeyError, ValueError, OSError):
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=DetectedFormat.DOCX,
        )
    except Exception:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=CORRUPT_MESSAGE,
            detected_format=DetectedFormat.DOCX,
        )
    return ContentResult(
        status=ValidationStatus.VALID,
        detected_format=DetectedFormat.DOCX,
    )


class FileValidator:
    def __init__(self, gateway: SupabaseGateway, settings: Settings) -> None:
        self._gateway = gateway
        self._libreoffice_binary = settings.libreoffice_binary
        self._exclusive_writer = settings.exclusive_draft_writer_enabled

    def validate(self, file_id: UUID) -> ValidateResponse:
        backfill_canonical_only = False
        try:
            context = self._gateway.get_validation_context(file_id)
        except GatewayUnavailable:
            return self._pending(file_id)

        if context.file_id != file_id:
            return self._pending(file_id)
        if context.validation_status is ValidationStatus.VALID:
            if not self._requires_canonical_artifact(context):
                return ValidateResponse(file_id=file_id, status=ValidationStatus.VALID)
            try:
                canonical_state = self._gateway.get_canonical_artifact_state(file_id)
            except GatewayUnavailable:
                return self._pending(file_id)
            if (
                canonical_state.file_id == file_id
                and canonical_state.canonical_sha256_hex is not None
            ):
                return ValidateResponse(file_id=file_id, status=ValidationStatus.VALID)
            backfill_canonical_only = True
        if context.validation_status is ValidationStatus.INVALID:
            return ValidateResponse(
                file_id=file_id,
                status=ValidationStatus.INVALID,
                message=context.validation_message or READ_MESSAGE,
            )

        try:
            original = self._gateway.download_original(
                context.original_bucket, context.original_object_path
            )
        except GatewayUnavailable:
            return self._pending(file_id)

        result = self._inspect_original(context, original)
        if result.status is ValidationStatus.PENDING:
            return self._pending(file_id)

        if backfill_canonical_only:
            if (
                result.status is not ValidationStatus.VALID
                or result.sha256_hex != context.sha256_hex
                or result.page_count != context.page_count
                or result.preview_bucket != context.preview_bucket
                or result.preview_object_path != context.preview_object_path
                or result.canonical_sha256_hex is None
            ):
                return self._pending(file_id)
            try:
                self._gateway.record_canonical_artifact(
                    file_id,
                    context.original_object_path,
                    result.canonical_sha256_hex,
                )
            except GatewayUnavailable:
                return self._resolve_completion_race(file_id)
            return ValidateResponse(file_id=file_id, status=ValidationStatus.VALID)

        completion = Completion(
            file_id=file_id,
            expected_original_object_path=context.original_object_path,
            validation_status=result.status,
            sha256_hex=result.sha256_hex,
            page_count=result.page_count,
            validation_message=(
                result.message if result.status is ValidationStatus.INVALID else None
            ),
            preview_bucket=result.preview_bucket,
            preview_object_path=result.preview_object_path,
            preview_generated_at=result.preview_generated_at,
        )
        try:
            self._gateway.complete_validation(completion)
        except GatewayUnavailable:
            return self._resolve_completion_race(file_id)

        if result.status is ValidationStatus.VALID and self._requires_canonical_artifact(context):
            if (
                result.canonical_sha256_hex is None
                or (
                    result.detected_format in {DetectedFormat.PNG, DetectedFormat.JPEG}
                    and (
                        context.service_code != "tarpaulin_printing"
                        or result.page_count != 1
                        or result.canonical_sha256_hex != result.sha256_hex
                    )
                )
            ):
                return self._pending(file_id)
            try:
                self._gateway.record_canonical_artifact(
                    file_id,
                    context.original_object_path,
                    result.canonical_sha256_hex,
                )
            except GatewayUnavailable:
                return self._resolve_completion_race(file_id)

        return ValidateResponse(
            file_id=file_id,
            status=result.status,
            message=result.message,
        )

    @staticmethod
    def _requires_canonical_artifact(context: ValidationContext) -> bool:
        extension = context.extension.strip().lower().removeprefix(".")
        return extension in {"pdf", "docx"} or (
            context.service_code == "tarpaulin_printing"
            and extension in {"png", "jpg", "jpeg"}
        )

    def validate_tarpaulin_revision(
        self, request: ValidateTarpaulinRevisionRequest
    ) -> ValidateTarpaulinRevisionResponse:
        try:
            content = self._gateway.download_original("order-files", request.object_path)
        except GatewayUnavailable:
            return ValidateTarpaulinRevisionResponse(
                order_id=request.order_id, status="pending", retryable=True,
                message=PENDING_MESSAGE,
            )
        if len(content) != request.size_bytes:
            return ValidateTarpaulinRevisionResponse(
                order_id=request.order_id, status="pending", retryable=True,
                message=PENDING_MESSAGE,
            )
        detected = detect_format(content)
        expected = {
            "application/pdf": DetectedFormat.PDF,
            "image/png": DetectedFormat.PNG,
            "image/jpeg": DetectedFormat.JPEG,
        }[request.mime_type]
        if detected is not expected:
            return ValidateTarpaulinRevisionResponse(
                order_id=request.order_id, status="invalid", message=FORMAT_MESSAGE,
            )
        result = validate_pdf(content) if detected is DetectedFormat.PDF else validate_image(content, detected)
        if result.status is not ValidationStatus.VALID or result.page_count != 1:
            return ValidateTarpaulinRevisionResponse(
                order_id=request.order_id, status="invalid",
                message=result.message or TARPAULIN_MESSAGE,
            )
        sha256_hex = hashlib.sha256(content).hexdigest()
        try:
            version = self._gateway.record_tarpaulin_layout_revision(
                order_id=request.order_id, uploaded_by=request.uploaded_by,
                expected_version=request.expected_version, file_name=request.file_name,
                object_path=request.object_path, mime_type=request.mime_type,
                size_bytes=request.size_bytes, sha256_hex=sha256_hex,
            )
        except GatewayUnavailable:
            return ValidateTarpaulinRevisionResponse(
                order_id=request.order_id, status="pending", retryable=True,
                message=PENDING_MESSAGE,
            )
        return ValidateTarpaulinRevisionResponse(
            order_id=request.order_id, status="valid", version=version,
        )

    def _inspect_original(
        self, context: ValidationContext, content: bytes
    ) -> ContentResult:
        actual_size = len(content)
        if actual_size != context.size_bytes:
            return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
        sha256_hex = hashlib.sha256(content).hexdigest()
        if actual_size == 0:
            return self._invalid(READ_MESSAGE, sha256_hex=sha256_hex)
        if actual_size > context.maximum_file_size_bytes:
            return self._invalid(FORMAT_MESSAGE, sha256_hex=sha256_hex)

        detected = detect_format(content)
        if detected is None or not self._format_is_authorized(context, detected):
            return self._invalid(FORMAT_MESSAGE, detected, sha256_hex=sha256_hex)

        if detected is DetectedFormat.PDF:
            result = validate_pdf(content)
        elif detected in {DetectedFormat.JPEG, DetectedFormat.PNG}:
            result = validate_image(content, detected)
        else:
            structure = validate_docx_structure(content)
            if structure.status is ValidationStatus.INVALID:
                return structure.model_copy(update={"sha256_hex": sha256_hex})
            return self._process_docx(context, content, sha256_hex)

        if result.status is ValidationStatus.INVALID:
            return result.model_copy(update={"sha256_hex": sha256_hex})
        if (
            context.service_code == "tarpaulin_printing"
            and result.page_count != 1
        ):
            return self._invalid(
                TARPAULIN_MESSAGE,
                detected,
                sha256_hex=sha256_hex,
                page_count=result.page_count,
            )
        return result.model_copy(
            update={
                "sha256_hex": sha256_hex,
                "canonical_sha256_hex": sha256_hex,
            }
        )

    def _format_is_authorized(
        self, context: ValidationContext, detected: DetectedFormat
    ) -> bool:
        extension = context.extension.strip().lower().removeprefix(".")
        mime_type = context.mime_type.strip().lower()
        allowed_extensions = {
            value.strip().lower().removeprefix(".")
            for value in context.allowed_extensions
        }
        allowed_mimes = {value.strip().lower() for value in context.allowed_mime_types}
        return (
            detected in SERVICE_FORMATS[context.service_code]
            and extension in FORMAT_EXTENSIONS[detected]
            and extension in allowed_extensions
            and FORMAT_MIME[detected] == mime_type
            and mime_type in allowed_mimes
        )

    def _process_docx(
        self,
        context: ValidationContext,
        content: bytes,
        sha256_hex: str,
    ) -> ContentResult:
        preview_path = (
            f"validation-previews/registered/{context.submission_id}/{context.file_id}.pdf"
        )
        managed = len(context.original_object_path.split('/')) == 5
        if managed and not self._exclusive_writer:
            # Rolling back enablement cannot downgrade an immutable managed
            # identity to the legacy reusable preview writer.
            return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
        try:
            if managed:
                recovered = self._gateway.find_managed_preview(context.file_id)
                if recovered is not None and not managed_preview_matches(
                    recovered, context.file_id, context.submission_id
                ):
                    return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
                if recovered is not None:
                    preview_path = recovered
                existing = self._gateway.lookup_preview(PREVIEW_BUCKET, recovered) if recovered else PreviewLookup(PreviewState.ABSENT)
            else:
                existing = self._gateway.lookup_preview(PREVIEW_BUCKET, preview_path)
        except GatewayUnavailable:
            return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)

        if existing.state is PreviewState.PRESENT:
            if existing.content is None:
                return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
            canonical_content = existing.content
            preview_result = validate_pdf(existing.content)
            if preview_result.status is not ValidationStatus.VALID:
                return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
        else:
            try:
                generated = generate_docx_preview(content, self._libreoffice_binary)
            except PreviewInfrastructureError:
                return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
            except PreviewContentError:
                return self._invalid(
                    PREVIEW_MESSAGE, DetectedFormat.DOCX, sha256_hex=sha256_hex
                )
            preview_result = validate_pdf(generated.content)
            if preview_result.status is not ValidationStatus.VALID:
                return self._invalid(
                    PREVIEW_MESSAGE, DetectedFormat.DOCX, sha256_hex=sha256_hex
                )
            if (
                context.service_code == "tarpaulin_printing"
                and preview_result.page_count != 1
            ):
                return self._invalid(
                    TARPAULIN_MESSAGE,
                    DetectedFormat.DOCX,
                    sha256_hex=sha256_hex,
                    page_count=preview_result.page_count,
                )
            try:
                if managed:
                    preview_path = self._gateway.upload_managed_preview(context.file_id, generated.content)
                else:
                    self._gateway.upload_preview(PREVIEW_BUCKET, preview_path, generated.content)
                canonical_content = generated.content
            except GatewayUnavailable:
                if managed:
                    # Never fall back to a legacy name or repeat a Storage
                    # request after an ambiguous managed write.
                    return ContentResult(status=ValidationStatus.PENDING, message=PENDING_MESSAGE)
                try:
                    raced = self._gateway.lookup_preview(PREVIEW_BUCKET, preview_path)
                except GatewayUnavailable:
                    return ContentResult(
                        status=ValidationStatus.PENDING, message=PENDING_MESSAGE
                    )
                if raced.state is not PreviewState.PRESENT or raced.content is None:
                    return ContentResult(
                        status=ValidationStatus.PENDING, message=PENDING_MESSAGE
                    )
                preview_result = validate_pdf(raced.content)
                if preview_result.status is not ValidationStatus.VALID:
                    return ContentResult(
                        status=ValidationStatus.PENDING, message=PENDING_MESSAGE
                    )
                canonical_content = raced.content

        if (
            context.service_code == "tarpaulin_printing"
            and preview_result.page_count != 1
        ):
            return self._invalid(
                TARPAULIN_MESSAGE,
                DetectedFormat.DOCX,
                sha256_hex=sha256_hex,
                page_count=preview_result.page_count,
            )
        return ContentResult(
            status=ValidationStatus.VALID,
            detected_format=DetectedFormat.DOCX,
            page_count=preview_result.page_count,
            sha256_hex=sha256_hex,
            canonical_sha256_hex=hashlib.sha256(canonical_content).hexdigest(),
            preview_bucket=PREVIEW_BUCKET,
            preview_object_path=preview_path,
            preview_generated_at=datetime.now(UTC),
        )

    def _resolve_completion_race(self, file_id: UUID) -> ValidateResponse:
        try:
            context = self._gateway.get_validation_context(file_id)
        except GatewayUnavailable:
            return self._pending(file_id)
        if context.file_id != file_id:
            return self._pending(file_id)
        if context.validation_status is ValidationStatus.VALID:
            if not self._requires_canonical_artifact(context):
                return ValidateResponse(file_id=file_id, status=ValidationStatus.VALID)
            try:
                canonical_state = self._gateway.get_canonical_artifact_state(file_id)
            except GatewayUnavailable:
                return self._pending(file_id)
            if (
                canonical_state.file_id == file_id
                and canonical_state.canonical_sha256_hex is not None
            ):
                return ValidateResponse(file_id=file_id, status=ValidationStatus.VALID)
        if context.validation_status is ValidationStatus.INVALID:
            return ValidateResponse(
                file_id=file_id,
                status=ValidationStatus.INVALID,
                message=context.validation_message or READ_MESSAGE,
            )
        return self._pending(file_id)

    @staticmethod
    def _invalid(
        message: str,
        detected: DetectedFormat | None = None,
        *,
        sha256_hex: str | None = None,
        page_count: int | None = None,
    ) -> ContentResult:
        return ContentResult(
            status=ValidationStatus.INVALID,
            message=message,
            detected_format=detected,
            sha256_hex=sha256_hex,
            page_count=page_count,
        )

    @staticmethod
    def _pending(file_id: UUID) -> ValidateResponse:
        return ValidateResponse(
            file_id=file_id,
            status=ValidationStatus.PENDING,
            retryable=True,
            message=PENDING_MESSAGE,
        )
