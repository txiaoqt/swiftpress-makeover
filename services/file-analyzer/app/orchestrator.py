from __future__ import annotations

from collections.abc import Mapping
from typing import Protocol
from uuid import UUID

from .models import (
    AnalysisLifecycleStatus,
    AnalysisArtifact,
    AnalysisState,
    AnalyzeOutcome,
    AnalyzeResponse,
    ClaimContext,
    ProcessorResult,
)
from .processors.book_binding import BookBindingProcessingError, BookBindingProcessor
from .processors.bw_print import BwPrintProcessingError, BwPrintProcessor
from .processors.colored_print import ColoredPrintProcessingError, ColoredPrintProcessor
from .settings import Settings
from .supabase_gateway import (
    AnalysisNotEligible,
    GatewayUnavailable,
    SupabaseGateway,
)


class Processor(Protocol):
    requires_artifact: bool

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None
    ) -> ProcessorResult: ...


class AnalysisOrchestrator:
    """Service-independent AFA lifecycle and bounded recovery coordinator."""

    def __init__(
        self,
        gateway: SupabaseGateway,
        settings: Settings,
        processors: Mapping[str, Processor] | None = None,
    ) -> None:
        self._gateway = gateway
        self._engine_version = settings.swiftpress_afa_engine_version
        self._processors = dict(
            processors
            or {
                BookBindingProcessor.service_code: BookBindingProcessor(),
                BwPrintProcessor.service_code: BwPrintProcessor(),
                ColoredPrintProcessor.service_code: ColoredPrintProcessor(),
            }
        )

    def analyze(self, file_id: UUID) -> AnalyzeResponse:
        try:
            analysis_id = self._gateway.queue_analysis(file_id)
            state = self._gateway.get_analysis_state(analysis_id)
        except AnalysisNotEligible:
            return self._unsupported(file_id)
        except GatewayUnavailable:
            return self._retryable(file_id)

        if state.analysis_id != analysis_id or state.file_id != file_id:
            return self._retryable(file_id, analysis_id=analysis_id)

        terminal = self._terminal_response(state)
        if terminal is not None:
            return terminal

        processor = self._processors.get(state.service_code)
        if processor is None:
            return self._unsupported(file_id, state)

        if (
            state.status is AnalysisLifecycleStatus.PROCESSING
            and state.engine_version != self._engine_version
        ):
            return self._in_progress(file_id, state)

        try:
            context = self._gateway.claim_analysis(
                analysis_id, self._engine_version
            )
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._recover_after_claim(file_id, analysis_id)

        if (
            context.analysis_id != analysis_id
            or context.file_id != file_id
            or context.service_code != state.service_code
            or context.engine_version != self._engine_version
        ):
            return self._retryable(file_id, state)

        artifact: AnalysisArtifact | None = None
        if getattr(processor, "requires_artifact", False):
            try:
                artifact = self._gateway.download_analysis_artifact(context)
            except AnalysisNotEligible:
                return self._fail_processing(
                    file_id, state, "artifact_ineligible", "Validated analysis artifact is unavailable."
                )
            except GatewayUnavailable:
                return self._retryable(file_id, state)

        try:
            result = processor.process(context, artifact)
        except (BookBindingProcessingError, BwPrintProcessingError, ColoredPrintProcessingError):
            return self._fail_processing(
                file_id, state, "analysis_content_error", "Document content could not be analyzed safely."
            )

        try:
            self._gateway.complete_analysis(analysis_id, result)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._recover_after_completion(file_id, analysis_id, state)

        return self._completed(file_id, state)

    def _fail_processing(
        self,
        file_id: UUID,
        state: AnalysisState,
        error_code: str,
        message: str,
    ) -> AnalyzeResponse:
        try:
            self._gateway.fail_analysis(state.analysis_id, error_code, message)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(file_id, state)
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=state.analysis_id,
            service_code=state.service_code,
            status=AnalyzeOutcome.FAILED,
            message="Analysis could not be completed.",
        )

    def _recover_after_claim(
        self, file_id: UUID, analysis_id: UUID
    ) -> AnalyzeResponse:
        try:
            state = self._gateway.get_analysis_state(analysis_id)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(file_id, analysis_id=analysis_id)

        if state.analysis_id != analysis_id or state.file_id != file_id:
            return self._retryable(file_id, analysis_id=analysis_id)

        terminal = self._terminal_response(state)
        if terminal is not None:
            return terminal
        if (
            state.status is AnalysisLifecycleStatus.PROCESSING
            and state.engine_version != self._engine_version
        ):
            return self._in_progress(file_id, state)
        return self._retryable(file_id, state)

    def _recover_after_completion(
        self, file_id: UUID, analysis_id: UUID, prior_state: AnalysisState
    ) -> AnalyzeResponse:
        try:
            state = self._gateway.get_analysis_state(analysis_id)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(file_id, prior_state)

        if state.analysis_id != analysis_id or state.file_id != file_id:
            return self._retryable(file_id, prior_state)

        terminal = self._terminal_response(state)
        if terminal is not None:
            return terminal
        return self._retryable(file_id, state)

    @staticmethod
    def _terminal_response(state: AnalysisState) -> AnalyzeResponse | None:
        if state.status is AnalysisLifecycleStatus.COMPLETED:
            return AnalysisOrchestrator._completed(state.file_id, state)
        if state.status is AnalysisLifecycleStatus.FAILED:
            return AnalyzeResponse(
                file_id=state.file_id,
                analysis_id=state.analysis_id,
                service_code=state.service_code,
                status=AnalyzeOutcome.FAILED,
                message="Analysis previously failed.",
            )
        return None

    @staticmethod
    def _completed(file_id: UUID, state: AnalysisState) -> AnalyzeResponse:
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=state.analysis_id,
            service_code=state.service_code,
            status=AnalyzeOutcome.COMPLETED,
        )

    @staticmethod
    def _unsupported(
        file_id: UUID, state: AnalysisState | None = None
    ) -> AnalyzeResponse:
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=state.analysis_id if state else None,
            service_code=state.service_code if state else None,
            status=AnalyzeOutcome.UNSUPPORTED,
            message="This analysis service is not implemented by this processor.",
        )

    @staticmethod
    def _in_progress(file_id: UUID, state: AnalysisState) -> AnalyzeResponse:
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=state.analysis_id,
            service_code=state.service_code,
            status=AnalyzeOutcome.IN_PROGRESS,
            retryable=True,
            message="Analysis is already processing under another engine.",
        )

    @staticmethod
    def _retryable(
        file_id: UUID,
        state: AnalysisState | None = None,
        analysis_id: UUID | None = None,
    ) -> AnalyzeResponse:
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=state.analysis_id if state else analysis_id,
            service_code=state.service_code if state else None,
            status=AnalyzeOutcome.RETRYABLE,
            retryable=True,
            message="Trusted analysis state is temporarily unavailable; retry later.",
        )
