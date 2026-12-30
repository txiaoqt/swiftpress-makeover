from __future__ import annotations

from collections.abc import Callable, Mapping
from concurrent.futures import Future, ThreadPoolExecutor
from time import monotonic
from typing import Protocol
from uuid import UUID

from .models import (
    AnalysisArtifact,
    AnalysisCancelled,
    AnalysisLifecycleStatus,
    AnalyzeOutcome,
    AnalyzeResponse,
    ClaimContext,
    ProcessorResult,
)
from .processors.book_binding import BookBindingProcessingError, BookBindingProcessor
from .processors.bw_print import BwPrintProcessingError, BwPrintProcessor
from .processors.bw_print_v9 import BwPrintV9Processor
from .processors.colored_print import ColoredPrintProcessingError, ColoredPrintProcessor
from .processors.colored_print_v6 import ColoredPrintV6Processor
from .processors.colored_print_v7 import ColoredPrintV7Processor, COMMERCIAL_TIER_POLICY
from .processors.colored_print_v8 import ColoredPrintV8Processor, COMMERCIAL_TIER_POLICY as V8_COMMERCIAL_TIER_POLICY
from .settings import Settings
from .supabase_gateway import AnalysisNotEligible, GatewayUnavailable, SupabaseGateway
from .supabase_gateway import transaction_rolled_back


class WorkerStopping(RuntimeError):
    """Cooperative shutdown or lease-loss checkpoint interrupted processing."""


class Processor(Protocol):
    requires_artifact: bool

    def process(
        self,
        context: ClaimContext,
        artifact: AnalysisArtifact | None = None,
        cancellation_checkpoint: Callable[[], None] | None = None,
    ) -> ProcessorResult: ...


class AnalysisOrchestrator:
    """Runs only database-owned attempts; it does not remember queued work."""

    def __init__(
        self,
        gateway: SupabaseGateway,
        settings: Settings,
        processors: Mapping[str, Processor] | None = None,
    ) -> None:
        self._gateway = gateway
        self._engine_version = settings.swiftpress_afa_engine_version
        self._default_processors = processors is None
        self._processors = dict(
            processors
            or {
                BookBindingProcessor.service_code: BookBindingProcessor(),
                BwPrintProcessor.service_code: BwPrintV9Processor(),
                ColoredPrintProcessor.service_code: ColoredPrintV6Processor(),
            }
        )

    def enqueue(self, file_id: UUID) -> AnalyzeResponse:
        try:
            analysis_id = self._gateway.queue_analysis(file_id)
        except AnalysisNotEligible:
            return AnalyzeResponse(
                file_id=file_id,
                status=AnalyzeOutcome.UNSUPPORTED,
                message="This file is not eligible for Automated File Analysis.",
            )
        except GatewayUnavailable:
            return self._retryable(file_id)
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=analysis_id,
            status=AnalyzeOutcome.QUEUED,
            message="Analysis is durably queued.",
        )

    def execute_claimed(
        self,
        context: ClaimContext,
        should_stop: Callable[[], bool] | None = None,
    ) -> AnalyzeResponse:
        if context.engine_version != self._engine_version:
            return self._retryable(context.file_id, context.analysis_id)
        processor = self._processors.get(context.service_code)
        if processor is None:
            return self._fail_processing(
                context, "unsupported_processor", "No trusted processor is available."
            )

        if self._default_processors and context.service_code == "colored_print" and context.colored_commercial_policy == COMMERCIAL_TIER_POLICY:
            processor = ColoredPrintV7Processor()
        if self._default_processors and context.service_code == "colored_print" and context.colored_commercial_policy == V8_COMMERCIAL_TIER_POLICY:
            processor = ColoredPrintV8Processor()

        # Only page-level callbacks may reuse a recent negative answer. Keep
        # the deadline private to this attempt, even when workers run in parallel.
        next_check = 0.0

        def checkpoint(*, force: bool = False) -> None:
            nonlocal next_check
            if force or monotonic() >= next_check:
                try:
                    canceled = self._gateway.is_cancellation_requested(context.analysis_id)
                except GatewayUnavailable:
                    # A failed read is not evidence that the job is still active.
                    next_check = 0.0
                else:
                    if canceled:
                        raise AnalysisCancelled
                    next_check = monotonic() + 0.5
            # Lease loss and shutdown must interrupt even between database reads.
            if should_stop is not None and should_stop():
                raise WorkerStopping

        artifact: AnalysisArtifact | None = None
        requires_artifact = getattr(processor, "requires_artifact", False)
        try:
            if requires_artifact and isinstance(self._gateway, SupabaseGateway):
                artifact = self._gateway.download_analysis_artifact(
                    context, before_download=lambda: checkpoint(force=True)
                )
            else:
                checkpoint(force=True)
                if requires_artifact:
                    artifact = self._gateway.download_analysis_artifact(context)
        except AnalysisCancelled:
            return self.cancel(context)
        except AnalysisNotEligible:
            if self.is_cancellation_requested(context.analysis_id):
                return self.cancel(context)
            return self._fail_processing(
                context,
                "artifact_ineligible",
                "Validated analysis artifact is unavailable.",
            )
        except GatewayUnavailable:
            return self._retryable(context.file_id, context.analysis_id)

        try:
            checkpoint(force=True)
            if context.service_code == "colored_print" and isinstance(self._gateway, SupabaseGateway):
                # Start the next read inside the existing 500 ms negative-cache window.
                # At its deadline, wait for an answer before processing more pages.
                with ThreadPoolExecutor(max_workers=1) as checks:
                    pending: Future[tuple[bool, float]] | None = None

                    def read_cancellation() -> tuple[bool, float]:
                        # Use the request start as the freshness bound for prefetched reads.
                        started = monotonic()
                        return self._gateway.is_cancellation_requested(context.analysis_id), started

                    def processing_checkpoint() -> None:
                        nonlocal pending, next_check
                        if should_stop is not None and should_stop():
                            raise WorkerStopping
                        now = monotonic()
                        if pending is not None and (pending.done() or now >= next_check):
                            try:
                                canceled, started = pending.result()
                            except GatewayUnavailable:
                                next_check = 0.0
                            else:
                                if canceled:
                                    raise AnalysisCancelled
                                next_check = started + 0.5
                            finally:
                                pending = None
                            now = monotonic()
                        if now >= next_check:
                            checkpoint()
                        elif pending is None and now + 0.25 >= next_check:
                            pending = checks.submit(read_cancellation)

                    result = processor.process(context, artifact, cancellation_checkpoint=processing_checkpoint)
                    processing_checkpoint()
            else:
                result = processor.process(context, artifact, cancellation_checkpoint=checkpoint)
            checkpoint(force=True)
            try:
                self._gateway.complete_analysis(
                    context.analysis_id, context.worker_id, result
                )
            except GatewayUnavailable as error:
                # Only a definite PostgreSQL transaction abort may retry
                # the same calculated result. A lost/ambiguous response must
                # follow the existing authoritative reconciliation path.
                cause = error.__cause__
                if not transaction_rolled_back(cause):
                    raise
                checkpoint(force=True)
                # The existing completion RPC fences the current worker and
                # unexpired lease. No document reprocessing or new admission.
                self._gateway.complete_analysis(
                    context.analysis_id, context.worker_id, result
                )
        except AnalysisCancelled:
            return self.cancel(context)
        except WorkerStopping:
            raise
        except (BookBindingProcessingError, BwPrintProcessingError, ColoredPrintProcessingError):
            if self.is_cancellation_requested(context.analysis_id):
                return self.cancel(context)
            return self._fail_processing(
                context,
                "analysis_content_error",
                "Document content could not be analyzed safely.",
            )
        except (GatewayUnavailable, AnalysisNotEligible):
            if self.is_cancellation_requested(context.analysis_id):
                return self.cancel(context)
            return self._recover_after_completion(context)

        return AnalyzeResponse(
            file_id=context.file_id,
            analysis_id=context.analysis_id,
            service_code=context.service_code,
            status=AnalyzeOutcome.COMPLETED,
        )

    def is_cancellation_requested(self, analysis_id: UUID) -> bool:
        try:
            return self._gateway.is_cancellation_requested(analysis_id)
        except GatewayUnavailable:
            return False

    def cancel(self, context: ClaimContext) -> AnalyzeResponse:
        try:
            submission_id = self._gateway.retire_canceled_analysis(context.analysis_id)
            self._gateway.finalize_canceled_submission(submission_id)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(context.file_id, context.analysis_id)
        return AnalyzeResponse(
            file_id=context.file_id,
            analysis_id=context.analysis_id,
            service_code=context.service_code,
            status=AnalyzeOutcome.CANCELED,
            message="Active order cancellation accepted.",
        )

    def _fail_processing(
        self, context: ClaimContext, error_code: str, message: str
    ) -> AnalyzeResponse:
        try:
            self._gateway.fail_analysis(
                context.analysis_id, context.worker_id, error_code, message
            )
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(context.file_id, context.analysis_id)
        return AnalyzeResponse(
            file_id=context.file_id,
            analysis_id=context.analysis_id,
            service_code=context.service_code,
            status=AnalyzeOutcome.FAILED,
            message="Analysis could not be completed.",
        )

    def _recover_after_completion(self, context: ClaimContext) -> AnalyzeResponse:
        try:
            state = self._gateway.get_analysis_state(context.analysis_id)
        except (GatewayUnavailable, AnalysisNotEligible):
            return self._retryable(context.file_id, context.analysis_id)
        if (
            state.analysis_id == context.analysis_id
            and state.file_id == context.file_id
            and state.status is AnalysisLifecycleStatus.COMPLETED
        ):
            return AnalyzeResponse(
                file_id=context.file_id,
                analysis_id=context.analysis_id,
                service_code=context.service_code,
                status=AnalyzeOutcome.COMPLETED,
            )
        return self._retryable(context.file_id, context.analysis_id)

    @staticmethod
    def _retryable(file_id: UUID, analysis_id: UUID | None = None) -> AnalyzeResponse:
        return AnalyzeResponse(
            file_id=file_id,
            analysis_id=analysis_id,
            status=AnalyzeOutcome.RETRYABLE,
            retryable=True,
            message="Trusted analysis state is temporarily unavailable; retry later.",
        )
