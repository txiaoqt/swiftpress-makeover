from __future__ import annotations

import asyncio
import threading
import time
from collections import deque
from datetime import datetime, timedelta, timezone
from uuid import UUID

import fitz

from app.models import AnalyzeOutcome, AnalyzeResponse, ClaimContext, RecoveryResult
from app.processors.colored_print import (
    RGB_CHROMA_NOISE_TOLERANCE,
    SOURCE_BLACK_MAXIMUM,
    SOURCE_WHITE_MINIMUM,
    _color_counts,
    _count_matching_colors,
    _count_matching_region_pixels,
    _count_vectorized_color_pixels,
)
from app.worker import DurableAnalysisWorker
from app.dispatch import DispatchEvent
from dispatch_fakes import MemoryBus


def test_vectorized_full_pixel_masks_are_exactly_histogram_equivalent() -> None:
    samples = bytes(
        (
            0, 0, 0,
            255, 255, 255,
            20, 21, 22,
            20, 21, 24,
            64, 64, 64,
            30, 80, 160,
            254, 254, 254,
            255, 254, 255,
        )
    )
    pixmap = fitz.Pixmap(fitz.csRGB, 4, 2, samples, False)
    rectangles = [(0, 0, 3, 1), (0, 1, 2, 2)]

    def chroma(rgb: tuple[int, int, int]) -> bool:
        return (
            max(rgb) > SOURCE_BLACK_MAXIMUM
            and min(rgb) < SOURCE_WHITE_MINIMUM
            and max(rgb) - min(rgb) > RGB_CHROMA_NOISE_TOLERANCE
        )

    def neutral(rgb: tuple[int, int, int]) -> bool:
        return (
            max(rgb) > SOURCE_BLACK_MAXIMUM
            and min(rgb) < SOURCE_WHITE_MINIMUM
            and max(rgb) - min(rgb) <= RGB_CHROMA_NOISE_TOLERANCE
        )

    historical = _count_matching_colors(_color_counts(pixmap), chroma)
    historical += _count_matching_region_pixels(pixmap, rectangles, neutral)
    assert _count_vectorized_color_pixels(pixmap, rectangles) == historical


def _claim(number: int, pages: int, attempt_count: int = 1) -> ClaimContext:
    now = datetime.now(timezone.utc)
    return ClaimContext.model_validate(
        {
            "analysis_id": UUID(int=number + 1),
            "file_id": UUID(int=number + 101),
            "submission_id": UUID(int=number + 201),
            "service_code": "colored_print",
            "extension": "pdf",
            "mime_type": "application/pdf",
            "page_count": pages,
            "original_bucket": "order-files",
            "original_object_path": f"registered/{number}.pdf",
            "preview_bucket": None,
            "preview_object_path": None,
            "engine_version": "afa-book-binding-test-v1",
            "worker_id": "unclaimed",
            "attempt_count": attempt_count,
            "queued_at": now - timedelta(seconds=1),
            "lease_expires_at": now + timedelta(seconds=120),
            "coverage_tiers": [],
        }
    )


class LaneGateway:
    def __init__(self) -> None:
        self.jobs = deque([_claim(1, 24), _claim(2, 1)])
        self.claimed: list[tuple[str, UUID, float]] = []
        self.lock = threading.Lock()

    def recover_stale_analyses(self, _max_attempts: int) -> RecoveryResult:
        return RecoveryResult(requeued=0, failed=0, canceled_submission_ids=[])

    def claim_next_analysis(
        self,
        worker_id: str,
        _engine: str,
        lane: str,
        _lease: int,
        _attempts: int,
        max_pages: int,
        _max_bytes: int,
    ) -> ClaimContext | None:
        with self.lock:
            index = next(
                (
                    index
                    for index, job in enumerate(self.jobs)
                    if lane == "general" or job.page_count <= max_pages
                ),
                None,
            )
            if index is None:
                return None
            context = self.jobs[index]
            del self.jobs[index]
            context = context.model_copy(update={"worker_id": worker_id})
            self.claimed.append((lane, context.analysis_id, time.monotonic()))
            return context

    def claim_event(self, event, worker_id, settings):
        with self.lock:
            context = next((job for job in self.jobs if job.analysis_id == event.analysis_id), None)
            if context is None: return "settled", None
            if event.lane == "interactive" and context.page_count > settings.swiftpress_afa_interactive_max_pages:
                return "invalid", None
            self.jobs.remove(context)
            self.claimed.append((event.lane, context.analysis_id, time.monotonic()))
            return "claimed", context.model_copy(update={"worker_id":worker_id})

    def renew_analysis_lease(self, *_args: object) -> bool:
        return True


class LaneOrchestrator:
    def __init__(self, heavy_finished: threading.Event, small_started: threading.Event) -> None:
        self.heavy_finished = heavy_finished
        self.small_started = small_started

    def execute_claimed(self, context: ClaimContext, _should_stop: object) -> AnalyzeResponse:
        if context.page_count > 10:
            time.sleep(0.25)
            self.heavy_finished.set()
        else:
            assert not self.heavy_finished.is_set()
            self.small_started.set()
        return AnalyzeResponse(
            file_id=context.file_id,
            analysis_id=context.analysis_id,
            service_code=context.service_code,
            status=AnalyzeOutcome.COMPLETED,
        )


def test_free_general_worker_starts_small_job_while_heavy_general_job_runs(settings) -> None:
    async def scenario() -> tuple[LaneGateway, bool]:
        gateway = LaneGateway()
        heavy_finished = threading.Event()
        small_started = threading.Event()
        orchestrator = LaneOrchestrator(heavy_finished, small_started)
        configured = settings.model_copy(
            update={"swiftpress_afa_poll_interval_seconds": 0.25}
        )
        bus = MemoryBus()
        for job in gateway.jobs:
            bus.publish(DispatchEvent(analysis_id=job.analysis_id,event_id=UUID(int=123),
                lane="general"))
        general = DurableAnalysisWorker(
            gateway, orchestrator, configured, worker_id="general", workload_class="general", transport=bus  # type: ignore[arg-type]
        )
        interactive = DurableAnalysisWorker(
            gateway, orchestrator, configured, worker_id="general", workload_class="general", transport=bus  # type: ignore[arg-type]
        )
        await general.start()
        for _ in range(50):
            if gateway.claimed:
                break
            await asyncio.sleep(0.005)
        await interactive.start()
        began_while_heavy_active = await asyncio.to_thread(small_started.wait, 1.0)
        await asyncio.gather(general.stop(), interactive.stop())
        return gateway, began_while_heavy_active

    gateway, began_while_heavy_active = asyncio.run(scenario())
    assert began_while_heavy_active
    assert [lane for lane, _analysis_id, _at in gateway.claimed[:2]] == [
        "general",
        "general",
    ]
    assert len({analysis_id for _lane, analysis_id, _at in gateway.claimed}) == 2


def test_each_worker_interpreter_executes_only_one_document(settings) -> None:
    worker = DurableAnalysisWorker(
        LaneGateway(),
        LaneOrchestrator(threading.Event(), threading.Event()),
        settings,
        workload_class="general",
    )  # type: ignore[arg-type]
    try:
        assert worker._processor_executor._max_workers == 1
        assert worker._heartbeat_executor._max_workers == 1
    finally:
        worker._processor_executor.shutdown(wait=True)
        worker._heartbeat_executor.shutdown(wait=True)


def test_recovered_heavy_job_remains_general_only() -> None:
    gateway = LaneGateway()
    gateway.jobs.clear()
    heavy = _claim(3, 24, attempt_count=2)
    gateway.jobs.append(heavy)

    assert (
        gateway.claim_next_analysis(
            "interactive", "engine", "interactive", 120, 3, 10, 10_485_760
        )
        is None
    )
    claimed = gateway.claim_next_analysis(
        "general", "engine", "general", 120, 3, 10, 10_485_760
    )
    assert claimed is not None
    assert claimed.analysis_id == heavy.analysis_id
    assert claimed.attempt_count == 2
