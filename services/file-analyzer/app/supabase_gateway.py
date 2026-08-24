from __future__ import annotations

from typing import Any
from uuid import UUID

from pydantic import TypeAdapter, ValidationError
from supabase import Client, create_client

from .models import AnalysisArtifact, AnalysisState, ClaimContext, ProcessorResult
from .settings import Settings


class GatewayUnavailable(RuntimeError):
    """A protected dependency did not produce a safe authoritative answer."""


class AnalysisNotEligible(RuntimeError):
    """The protected database boundary rejected the file or analysis."""


_UUID_ADAPTER = TypeAdapter(UUID)


def _error_code(error: Exception) -> str | None:
    candidates: list[Any] = [getattr(error, "code", None)]
    possible_dicts = [getattr(error, "error", None)]
    if error.args:
        possible_dicts.append(error.args[0])
    for value in possible_dicts:
        if isinstance(value, dict):
            candidates.append(value.get("code"))
    return next(
        (str(candidate) for candidate in candidates if candidate is not None),
        None,
    )


class SupabaseGateway:
    """Sole service-role boundary for protected RPC state and private artifacts."""

    def __init__(self, settings: Settings, client: Client | None = None) -> None:
        self._client = client or create_client(
            str(settings.supabase_url),
            settings.supabase_service_role_key.get_secret_value(),
        )

    def _execute(self, name: str, parameters: dict[str, object]) -> Any:
        try:
            return self._client.rpc(name, parameters).execute().data
        except Exception as error:
            if _error_code(error) == "P0002":
                raise AnalysisNotEligible("analysis is not eligible") from error
            raise GatewayUnavailable(f"{name} is unavailable") from error

    def queue_analysis(self, file_id: UUID) -> UUID:
        data = self._execute(
            "queue_registered_customer_file_analysis",
            {"p_file_id": str(file_id)},
        )
        try:
            return _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis queue returned an invalid response") from error

    def get_analysis_state(self, analysis_id: UUID) -> AnalysisState:
        data = self._execute(
            "get_registered_customer_file_analysis_state",
            {"p_analysis_id": str(analysis_id)},
        )
        try:
            return AnalysisState.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis state returned an invalid response") from error

    def claim_analysis(self, analysis_id: UUID, engine_version: str) -> ClaimContext:
        data = self._execute(
            "claim_registered_customer_file_analysis",
            {
                "p_analysis_id": str(analysis_id),
                "p_engine_version": engine_version,
            },
        )
        try:
            return ClaimContext.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis claim returned an invalid response") from error

    def download_analysis_artifact(self, context: ClaimContext) -> AnalysisArtifact:
        if context.service_code != "bw_print":
            raise AnalysisNotEligible("this analysis does not require a private artifact")

        if context.extension == "pdf":
            bucket = context.original_bucket
            object_path = context.original_object_path
            source = "validated_original"
        elif context.extension == "docx":
            bucket = context.preview_bucket
            object_path = context.preview_object_path
            source = "validated_preview"
        else:
            raise AnalysisNotEligible("the validated artifact format is unsupported")

        if not bucket or not object_path:
            raise AnalysisNotEligible("the validated analysis artifact is unavailable")

        try:
            content = self._client.storage.from_(bucket).download(object_path)
        except Exception as error:
            raise GatewayUnavailable("analysis artifact download is unavailable") from error
        if not isinstance(content, bytes) or not content.startswith(b"%PDF-"):
            raise AnalysisNotEligible("analysis artifact is not a validated PDF representation")
        return AnalysisArtifact(content=content, source=source)

    def complete_analysis(
        self, analysis_id: UUID, result: ProcessorResult
    ) -> UUID:
        data = self._execute(
            "complete_registered_customer_file_analysis",
            {
                "p_analysis_id": str(analysis_id),
                "p_total_pages": result.total_pages,
                "p_summary": result.summary,
                "p_page_results": result.page_results,
            },
        )
        try:
            completed_id = _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable(
                "analysis completion returned an invalid response"
            ) from error
        if completed_id != analysis_id:
            raise GatewayUnavailable("analysis completion identity does not match")
        return completed_id

    def fail_analysis(
        self, analysis_id: UUID, error_code: str, error_message: str
    ) -> UUID:
        data = self._execute(
            "fail_registered_customer_file_analysis",
            {
                "p_analysis_id": str(analysis_id),
                "p_error_code": error_code,
                "p_error_message": error_message,
            },
        )
        try:
            failed_id = _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis failure returned an invalid response") from error
        if failed_id != analysis_id:
            raise GatewayUnavailable("analysis failure identity does not match")
        return failed_id

