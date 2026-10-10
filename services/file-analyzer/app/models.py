from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator


class AnalysisCancelled(RuntimeError):
    """The durable active-order cancellation signal was observed safely."""


class AnalysisLifecycleStatus(StrEnum):
    QUEUED = "queued"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"


class AnalyzeOutcome(StrEnum):
    QUEUED = "queued"
    COMPLETED = "completed"
    FAILED = "failed"
    UNSUPPORTED = "unsupported"
    IN_PROGRESS = "in_progress"
    RETRYABLE = "retryable"
    CANCELED = "canceled"


class AnalyzeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID


class AnalyzeResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    file_id: UUID
    analysis_id: UUID | None = None
    service_code: str | None = None
    status: AnalyzeOutcome
    retryable: bool = False
    message: str | None = None


class AnalysisState(BaseModel):
    model_config = ConfigDict(extra="forbid")

    analysis_id: UUID
    file_id: UUID
    service_code: Literal["bw_print", "colored_print", "book_binding"]
    status: AnalysisLifecycleStatus
    engine_version: str | None
    validated_page_count: int = Field(gt=0)
    total_pages: int | None = Field(default=None, gt=0)
    summary: dict[str, object]
    error_code: str | None
    error_message: str | None
    started_at: datetime | None
    completed_at: datetime | None
    page_analysis_count: int = Field(ge=0)


class CoverageTier(BaseModel):
    model_config = ConfigDict(extra="forbid")

    coverage_tier_id: UUID
    tier_code: str
    display_name: str
    trigger_type: str
    minimum_coverage_pct: float | None
    maximum_coverage_pct: float | None


class ClaimContext(BaseModel):
    model_config = ConfigDict(extra="forbid")

    analysis_id: UUID
    file_id: UUID
    submission_id: UUID
    service_code: Literal["bw_print", "colored_print", "book_binding"]
    extension: str
    mime_type: str
    page_count: int = Field(gt=0)
    original_bucket: str | None
    original_object_path: str | None
    preview_bucket: str | None
    preview_object_path: str | None
    engine_version: str
    worker_id: str = Field(
        min_length=1,
        max_length=128,
        pattern=r"^[^\x00-\x1f\x7f-\x9f]+$",
    )
    attempt_count: int = Field(ge=1)
    queued_at: datetime
    lease_expires_at: datetime
    coverage_tiers: list[CoverageTier] | None
    colored_commercial_policy: str | None = None

    @field_validator("engine_version")
    @classmethod
    def reject_blank_engine_version(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("trusted claim context contains a blank engine version")
        return value


class ProcessorResult(BaseModel):
    model_config = ConfigDict(extra="forbid")

    total_pages: int = Field(gt=0)
    summary: dict[str, object]
    page_results: list[dict[str, object]]


class RecoveryResult(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    requeued: int = Field(ge=0)
    failed: int = Field(ge=0)
    canceled_submission_ids: list[UUID]


class ReleaseResult(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    released: bool
    canceled_submission_id: UUID | None


class AnalysisArtifact(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    content: bytes
    media_type: Literal["application/pdf"] = "application/pdf"
    source: Literal["validated_original", "validated_preview"]


class CanonicalArtifactContext(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    file_id: UUID
    extension: Literal["pdf", "docx"]
    canonical_bucket: str
    canonical_object_path: str
    canonical_mime_type: Literal["application/pdf"]
    canonical_sha256_hex: str = Field(pattern=r"^[0-9a-f]{64}$")
    canonical_page_count: int = Field(gt=0)

    @field_validator("canonical_bucket", "canonical_object_path")
    @classmethod
    def reject_blank_canonical_identity(cls, value: str) -> str:
        if not value.strip() or "://" in value:
            raise ValueError("trusted canonical object identity is invalid")
        return value

