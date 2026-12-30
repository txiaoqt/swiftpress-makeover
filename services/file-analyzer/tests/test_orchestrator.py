from __future__ import annotations

from uuid import UUID

import pytest

from app.models import AnalyzeOutcome, ClaimContext, ProcessorResult
from app.orchestrator import AnalysisOrchestrator, WorkerStopping
from app.processors.bw_print_v9 import BwPrintV9Processor


FILE_ID = UUID("00000000-0000-0000-0000-000000000601")
ANALYSIS_ID = UUID("00000000-0000-0000-0000-000000000602")
SUBMISSION_ID = UUID("00000000-0000-0000-0000-000000000603")


def test_default_bw_dispatch_is_v9_without_changing_worker_version(settings):
    subject = AnalysisOrchestrator(Gateway(), settings)  # type: ignore[arg-type]
    assert isinstance(subject._processors['bw_print'], BwPrintV9Processor)
    assert subject._engine_version == settings.swiftpress_afa_engine_version


def context(service_code: str = "book_binding") -> ClaimContext:
    return ClaimContext.model_validate(
        {
            "analysis_id": ANALYSIS_ID,
            "file_id": FILE_ID,
            "submission_id": SUBMISSION_ID,
            "service_code": service_code,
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
    )


class Processor:
    requires_artifact = False

    def __init__(self) -> None:
        self.checkpoints = 0

    def process(self, claim: ClaimContext, artifact=None, cancellation_checkpoint=None):
        assert claim.worker_id == "worker-test"
        assert artifact is None
        cancellation_checkpoint()
        self.checkpoints += 1
        return ProcessorResult(total_pages=claim.page_count, summary={}, page_results=[])


class Gateway:
    def __init__(self) -> None:
        self.calls: list[tuple[str, object]] = []
        self.canceled = False

    def queue_analysis(self, file_id: UUID) -> UUID:
        self.calls.append(("queue", file_id))
        return ANALYSIS_ID

    def is_cancellation_requested(self, analysis_id: UUID) -> bool:
        self.calls.append(("cancel-check", analysis_id))
        return self.canceled

    def complete_analysis(self, analysis_id: UUID, worker_id: str, result: ProcessorResult) -> UUID:
        self.calls.append(("complete", (analysis_id, worker_id, result)))
        return analysis_id

    def fail_analysis(self, *args: object) -> UUID:
        self.calls.append(("fail", args))
        return ANALYSIS_ID

    def retire_canceled_analysis(self, analysis_id: UUID) -> UUID:
        self.calls.append(("retire", analysis_id))
        return SUBMISSION_ID

    def finalize_canceled_submission(self, submission_id: UUID) -> None:
        self.calls.append(("finalize", submission_id))


def test_request_handoff_only_persists_queue(settings) -> None:
    gateway = Gateway()
    subject = AnalysisOrchestrator(gateway, settings, {})  # type: ignore[arg-type]
    response = subject.enqueue(FILE_ID)
    assert response.status is AnalyzeOutcome.QUEUED
    assert gateway.calls == [("queue", FILE_ID)]


def test_claimed_attempt_completes_with_exact_worker_ownership(settings) -> None:
    gateway = Gateway()
    processor = Processor()
    subject = AnalysisOrchestrator(
        gateway, settings, {"book_binding": processor}  # type: ignore[arg-type]
    )
    response = subject.execute_claimed(context())
    assert response.status is AnalyzeOutcome.COMPLETED
    complete = next(call for call in gateway.calls if call[0] == "complete")
    assert complete[1][1] == "worker-test"  # type: ignore[index]
    assert processor.checkpoints == 1


def test_cancellation_prevents_completion(settings) -> None:
    gateway = Gateway()
    gateway.canceled = True
    subject = AnalysisOrchestrator(
        gateway, settings, {"book_binding": Processor()}  # type: ignore[arg-type]
    )
    response = subject.execute_claimed(context())
    assert response.status is AnalyzeOutcome.CANCELED
    assert all(call[0] != "complete" for call in gateway.calls)
    assert [call[0] for call in gateway.calls][-2:] == ["retire", "finalize"]


def test_dense_checkpoints_keep_final_cancellation_check(settings, monkeypatch):
    monkeypatch.setattr("app.orchestrator.monotonic", lambda: 1.0)
    gateway = Gateway()

    class Pages(Processor):
        def process(self, claim, artifact=None, cancellation_checkpoint=None):
            for _ in range(103):
                cancellation_checkpoint()
            gateway.canceled = True
            return ProcessorResult(total_pages=claim.page_count, summary={}, page_results=[])

    subject = AnalysisOrchestrator(gateway, settings, {"book_binding": Pages()})
    assert subject.execute_claimed(context()).status is AnalyzeOutcome.CANCELED
    assert [op for op, _ in gateway.calls] == ["cancel-check"] * 3 + ["retire", "finalize"]


def test_mid_processing_cancel_at_deadline(settings, monkeypatch):
    now = 1.0
    monkeypatch.setattr("app.orchestrator.monotonic", lambda: now)
    gateway = Gateway()

    class Pages(Processor):
        def process(self, claim, artifact=None, cancellation_checkpoint=None):
            nonlocal now
            gateway.canceled = True
            now += 0.5
            cancellation_checkpoint()
            pytest.fail("processing continued after cancellation")

    subject = AnalysisOrchestrator(gateway, settings, {"book_binding": Pages()})
    assert subject.execute_claimed(context()).status is AnalyzeOutcome.CANCELED
    assert all(op != "complete" for op, _ in gateway.calls)


def test_stop_is_checked_even_inside_reuse_window(settings, monkeypatch):
    monkeypatch.setattr("app.orchestrator.monotonic", lambda: 1.0)
    gateway = Gateway()
    subject = AnalysisOrchestrator(gateway, settings, {"book_binding": Processor()})
    with pytest.raises(WorkerStopping):
        subject.execute_claimed(context(), should_stop=iter([False, False, True]).__next__)
    assert [op for op, _ in gateway.calls] == ["cancel-check"] * 2


def test_failed_read_is_rechecked_at_next_checkpoint(settings, monkeypatch):
    from app.supabase_gateway import GatewayUnavailable

    monkeypatch.setattr("app.orchestrator.monotonic", lambda: 1.0)
    gateway = Gateway()
    answers = iter([False, GatewayUnavailable("timeout"), True])

    def read(_):
        answer = next(answers)
        if isinstance(answer, Exception):
            raise answer
        return answer

    gateway.is_cancellation_requested = read
    processor = Processor()
    subject = AnalysisOrchestrator(gateway, settings, {"book_binding": processor})
    assert subject.execute_claimed(context()).status is AnalyzeOutcome.CANCELED
    assert processor.checkpoints == 0


def test_shutdown_checkpoint_never_completes(settings) -> None:
    gateway = Gateway()
    subject = AnalysisOrchestrator(
        gateway, settings, {"book_binding": Processor()}  # type: ignore[arg-type]
    )
    try:
        subject.execute_claimed(context(), should_stop=lambda: True)
    except WorkerStopping:
        pass
    else:
        raise AssertionError("shutdown must interrupt the owned attempt")
    assert all(call[0] != "complete" for call in gateway.calls)


def test_definite_completion_timeout_retries_same_result_once(settings):
    from app.supabase_gateway import GatewayUnavailable
    class TimeoutError57014(Exception):
        code = "57014"
    class TimeoutGateway(Gateway):
        def complete_analysis(self, analysis_id, worker_id, result):
            super().complete_analysis(analysis_id, worker_id, result)
            if sum(call[0] == "complete" for call in self.calls) == 1:
                raise GatewayUnavailable("completion unavailable") from TimeoutError57014()
            return analysis_id
    gateway, processor = TimeoutGateway(), Processor()
    subject = AnalysisOrchestrator(gateway, settings, {"book_binding": processor})
    assert subject.execute_claimed(context()).status is AnalyzeOutcome.COMPLETED
    attempts = [call[1] for call in gateway.calls if call[0] == "complete"]
    assert len(attempts) == 2 and attempts[0] == attempts[1]
    assert processor.checkpoints == 1


def test_colored_prefetch_detects_cancellation_before_next_page_or_publish(settings, monkeypatch):
    from threading import Event
    from app.supabase_gateway import SupabaseGateway

    clock = [0.0]
    monkeypatch.setattr("app.orchestrator.monotonic", lambda: clock[0])
    received = Event()

    class NetworkGateway(Gateway, SupabaseGateway):
        def is_cancellation_requested(self, analysis_id):
            super().is_cancellation_requested(analysis_id)
            if len(self.calls) >= 3:
                received.set()
                return True
            return False

    class ColoredProcessor(Processor):
        def process(self, claim, artifact=None, cancellation_checkpoint=None):
            clock[0] = 0.3
            cancellation_checkpoint()
            assert received.wait(1), "the worker should read while the page is still running"
            clock[0] = 0.51
            cancellation_checkpoint()
            pytest.fail("processing continued after cancellation")

    gateway = NetworkGateway()
    subject = AnalysisOrchestrator(gateway, settings, {"colored_print": ColoredProcessor()})
    assert subject.execute_claimed(context("colored_print")).status is AnalyzeOutcome.CANCELED
    assert not any(name == "complete" for name, _ in gateway.calls)
