from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator


class ValidationStatus(StrEnum):
    PENDING = "pending"
    VALID = "valid"
    INVALID = "invalid"


class ValidateRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID


class ValidateResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID
    status: ValidationStatus
    retryable: bool = False
    message: str | None = None


class ValidationContext(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID
    submission_id: UUID
    service_code: Literal[
        "bw_print",
        "colored_print",
        "book_binding",
        "photo_print",
        "tarpaulin_printing",
    ]
    original_file_name: str
    mime_type: str
    extension: str
    size_bytes: int = Field(gt=0)
    original_bucket: str
    original_object_path: str
    validation_status: ValidationStatus
    validation_message: str | None
    sha256_hex: str | None
    page_count: int | None
    preview_bucket: str | None
    preview_object_path: str | None
    preview_generated_at: datetime | None
    maximum_file_size_bytes: int = Field(gt=0)
    allowed_extensions: list[str]
    allowed_mime_types: list[str]

    @field_validator(
        "original_bucket",
        "original_object_path",
        "original_file_name",
        "mime_type",
        "extension",
    )
    @classmethod
    def reject_blank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("trusted context contains a blank required value")
        return value

    @field_validator("allowed_extensions", "allowed_mime_types")
    @classmethod
    def reject_empty_lists(cls, value: list[str]) -> list[str]:
        if not value or any(not item.strip() for item in value):
            raise ValueError("trusted context contains an invalid allowed-format list")
        return value


class Completion(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID
    expected_original_object_path: str
    validation_status: Literal[ValidationStatus.VALID, ValidationStatus.INVALID]
    sha256_hex: str | None = None
    page_count: int | None = Field(default=None, gt=0)
    validation_message: str | None = None
    preview_bucket: str | None = None
    preview_object_path: str | None = None
    preview_generated_at: datetime | None = None


class DetectedFormat(StrEnum):
    PDF = "pdf"
    DOCX = "docx"
    JPEG = "jpeg"
    PNG = "png"


class ContentResult(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: ValidationStatus
    message: str | None = None
    detected_format: DetectedFormat | None = None
    page_count: int | None = None
    sha256_hex: str | None = None
    canonical_sha256_hex: str | None = None
    preview_bucket: str | None = None
    preview_object_path: str | None = None
    preview_generated_at: datetime | None = None


class CanonicalArtifactState(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID
    canonical_sha256_hex: str | None = None
