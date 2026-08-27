from __future__ import annotations

from collections import deque
from uuid import UUID
import fitz

from app.models import (
    AnalysisArtifact,
    AnalysisState,
    AnalyzeOutcome,
    ClaimContext,
    ProcessorResult,
)
from app.orchestrator import AnalysisOrchestrator
from app.settings import Settings
from app.supabase_gateway import AnalysisNotEligible, GatewayUnavailable


FILE_ID = UUID("00000000-0000-0000-0000-000000000601")
ANALYSIS_ID = UUID("00000000-0000-0000-0000-000000000602")
ENGINE = "afa-book-binding-test-v1"


def state(status: str = "queued", **changes: object) -> AnalysisState:
    values: dict[str, object] = {
        "analysis_id": ANALYSIS_ID,
        "file_id": FILE_ID,
        "service_code": "book_binding",
        "status": status,
        "engine_version": ENGINE if status != "queued" else None,
        "validated_page_count": 12,
        "total_pages": 12 if status == "completed" else None,
        "summary": {},
        "error_code": "safe_failure" if status == "failed" else None,
        "error_message": "Analysis failed." if status == "failed" else None,
        "started_at": None,
        "completed_at": None,
        "page_analysis_count": 0,
    }
    values.update(changes)
    return AnalysisState.model_validate(values)


def claim(**changes: object) -> ClaimContext:
    values: dict[str, object] = {
        "analysis_id": ANALYSIS_ID,
        "file_id": FILE_ID,
        "submission_id": "00000000-0000-0000-0000-000000000603",
        "service_code": "book_binding",
        "extension": "pdf",
        "mime_type": "application/pdf",
        "page_count": 12,
        "original_bucket": "order-files",
        "original_object_path": "registered/private.pdf",
        "preview_bucket": None,
        "preview_object_path": None,
        "engine_version": ENGINE,
        "coverage_tiers": None,
    }
    values.update(changes)
    return ClaimContext.model_validate(values)


class Gateway:
    def __init__(self, states: list[AnalysisState] | None = None) -> None:
        self.states = deque(states or [state()])
        self.calls: list[tuple[str, object]] = []
        self.queue_error: Exception | None = None
        self.state_error: Exception | None = None
        self.claim_error: Exception | None = None
        self.complete_error: Exception | None = None
        self.artifact_error: Exception | None = None
        self.context = claim()

    def queue_analysis(self, file_id: UUID) -> UUID:
        self.calls.append(("queue", file_id))
        if self.queue_error:
            raise self.queue_error
        return ANALYSIS_ID

    def get_analysis_state(self, analysis_id: UUID) -> AnalysisState:
        self.calls.append(("state", analysis_id))
        if self.state_error:
            raise self.state_error
        return self.states.popleft() if len(self.states) > 1 else self.states[0]

    def claim_analysis(self, analysis_id: UUID, engine: str) -> ClaimContext:
        self.calls.append(("claim", (analysis_id, engine)))
        if self.claim_error:
            raise self.claim_error
        return self.context

    def complete_analysis(self, analysis_id: UUID, result: ProcessorResult) -> UUID:
        self.calls.append(("complete", (analysis_id, result)))
        if self.complete_error:
            raise self.complete_error
        return analysis_id

    def download_analysis_artifact(self, context: ClaimContext) -> AnalysisArtifact:
        self.calls.append(("artifact", context.file_id))
        if self.artifact_error:
            raise self.artifact_error
        document = fitz.open()
        for _ in range(context.page_count):
            document.new_page()
        content = document.tobytes()
        document.close()
        return AnalysisArtifact(content=content, source="validated_original")

    def fail_analysis(self, *args: object) -> UUID:
        self.calls.append(("fail", args))
        return ANALYSIS_ID


def orchestrator(settings: Settings, gateway: Gateway) -> AnalysisOrchestrator:
    return AnalysisOrchestrator(gateway, settings)  # type: ignore[arg-type]


def names(gateway: Gateway) -> list[str]:
    return [name for name, _ in gateway.calls]


def test_book_binding_runs_queue_state_claim_complete(settings: Settings) -> None:
    gateway = Gateway()
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "complete"]


def test_book_binding_uses_trusted_page_count_and_empty_results(settings: Settings) -> None:
    gateway = Gateway()
    orchestrator(settings, gateway).analyze(FILE_ID)
    result = gateway.calls[-1][1][1]  # type: ignore[index]
    assert result.total_pages == 12
    assert result.page_results == []
    assert "price" not in result.summary


def test_engine_version_comes_only_from_settings(settings: Settings) -> None:
    gateway = Gateway()
    orchestrator(settings, gateway).analyze(FILE_ID)
    assert gateway.calls[2] == ("claim", (ANALYSIS_ID, ENGINE))


def test_completed_retry_is_returned_without_claim(settings: Settings) -> None:
    gateway = Gateway([state("completed")])
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state"]


def test_failed_state_is_not_reset_or_claimed(settings: Settings) -> None:
    gateway = Gateway([state("failed")])
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.FAILED
    assert names(gateway) == ["queue", "state"]


def test_same_engine_processing_is_retried_idempotently(settings: Settings) -> None:
    gateway = Gateway([state("processing")])
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "complete"]


def test_different_engine_processing_is_not_stolen(settings: Settings) -> None:
    gateway = Gateway([state("processing", engine_version="other-engine")])
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.IN_PROGRESS
    assert names(gateway) == ["queue", "state"]


def test_bw_is_claimed_with_private_artifact_and_completed(settings: Settings) -> None:
    class Processor:
        requires_artifact = True

        def process(
            self, context: ClaimContext, artifact: AnalysisArtifact | None = None
        ) -> ProcessorResult:
            assert artifact is not None
            return ProcessorResult(total_pages=12, summary={}, page_results=[])

    gateway = Gateway([state(service_code="bw_print")])
    gateway.context = claim(service_code="bw_print", coverage_tiers=[])
    response = AnalysisOrchestrator(
        gateway, settings, {"bw_print": Processor()}  # type: ignore[arg-type]
    ).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "complete"]


def test_ineligible_private_artifact_marks_claimed_bw_analysis_failed(
    settings: Settings,
) -> None:
    gateway = Gateway([state(service_code="bw_print")])
    gateway.context = claim(service_code="bw_print", coverage_tiers=[])
    gateway.artifact_error = AnalysisNotEligible("invalid artifact")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.FAILED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "fail"]


def test_private_artifact_outage_is_retryable_without_false_failure(
    settings: Settings,
) -> None:
    gateway = Gateway([state(service_code="bw_print")])
    gateway.context = claim(service_code="bw_print", coverage_tiers=[])
    gateway.artifact_error = GatewayUnavailable("storage outage")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert names(gateway) == ["queue", "state", "claim", "artifact"]


def test_colored_is_claimed_with_canonical_artifact_and_completed(settings: Settings) -> None:
    gateway = Gateway([state(service_code="colored_print")])
    gateway.context = claim(
        service_code="colored_print",
        page_count=12,
        coverage_tiers=[
            {
                "coverage_tier_id": "00000000-0000-0000-0000-000000000611",
                "tier_code": "colored_blank",
                "display_name": "Blank",
                "trigger_type": "blank_content",
                "minimum_coverage_pct": None,
                "maximum_coverage_pct": None,
            },
            {
                "coverage_tier_id": "00000000-0000-0000-0000-000000000612",
                "tier_code": "colored_minimum",
                "display_name": "Minimum Color",
                "trigger_type": "percentage_range",
                "minimum_coverage_pct": 0.01,
                "maximum_coverage_pct": 8.57,
            },
            {
                "coverage_tier_id": "00000000-0000-0000-0000-000000000613",
                "tier_code": "colored_quarter",
                "display_name": "Quarter Color",
                "trigger_type": "percentage_range",
                "minimum_coverage_pct": 8.58,
                "maximum_coverage_pct": 13.29,
            },
            {
                "coverage_tier_id": "00000000-0000-0000-0000-000000000614",
                "tier_code": "colored_medium",
                "display_name": "Medium Color",
                "trigger_type": "percentage_range",
                "minimum_coverage_pct": 13.30,
                "maximum_coverage_pct": 19.95,
            },
            {
                "coverage_tier_id": "00000000-0000-0000-0000-000000000615",
                "tier_code": "colored_whole",
                "display_name": "Whole Color",
                "trigger_type": "percentage_range",
                "minimum_coverage_pct": 19.96,
                "maximum_coverage_pct": 100,
            },
        ],
    )
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "complete"]


def test_non_afa_database_rejection_is_not_processed(settings: Settings) -> None:
    gateway = Gateway()
    gateway.queue_error = AnalysisNotEligible("photo or tarpaulin")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.UNSUPPORTED
    assert names(gateway) == ["queue"]


def test_temporary_queue_outage_is_retryable_and_never_failed(settings: Settings) -> None:
    gateway = Gateway()
    gateway.queue_error = GatewayUnavailable("outage")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert "fail" not in names(gateway)


def test_ambiguous_completion_reconciles_completed_state(settings: Settings) -> None:
    gateway = Gateway([state(), state("completed")])
    gateway.complete_error = GatewayUnavailable("response lost")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.COMPLETED
    assert names(gateway) == ["queue", "state", "claim", "artifact", "complete", "state"]


def test_ambiguous_completion_still_processing_is_retryable(settings: Settings) -> None:
    gateway = Gateway([state(), state("processing")])
    gateway.complete_error = GatewayUnavailable("response lost")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert "fail" not in names(gateway)


def test_ambiguous_claim_is_reconciled_without_false_failure(settings: Settings) -> None:
    gateway = Gateway([state(), state("processing")])
    gateway.claim_error = GatewayUnavailable("response lost")
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert names(gateway) == ["queue", "state", "claim", "state"]


def test_claim_context_identity_mismatch_fails_closed(settings: Settings) -> None:
    gateway = Gateway()
    gateway.context = claim(file_id=UUID(int=999))
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert "complete" not in names(gateway)


def test_state_identity_mismatch_fails_closed_before_claim(settings: Settings) -> None:
    gateway = Gateway([state(file_id=UUID(int=998))])
    response = orchestrator(settings, gateway).analyze(FILE_ID)
    assert response.status is AnalyzeOutcome.RETRYABLE
    assert names(gateway) == ["queue", "state"]
