from __future__ import annotations

import asyncio
import threading
import time
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import UUID

import pytest

from app.models import (
    AnalyzeOutcome,
    AnalyzeResponse,
    ClaimContext,
    ProcessorResult,
    RecoveryResult,
    ReleaseResult,
)
from app.orchestrator import AnalysisOrchestrator
from app.worker import DurableAnalysisWorker
from dispatch_fakes import MemoryBus
from app.dispatch import DispatchEvent
from test_gateway import ANALYSIS_ID
from test_mr02_policy_capability import POLICY, setup_claim


def claim(number: int) -> ClaimContext:
    now = datetime.now(timezone.utc)
    return ClaimContext.model_validate(
        {
            "analysis_id": UUID(int=number + 1),
            "file_id": UUID(int=number + 1001),
            "submission_id": UUID(int=number + 2001),
            "service_code": "bw_print",
            "extension": "pdf",
            "mime_type": "application/pdf",
            "page_count": 1,
            "original_bucket": "order-files",
            "original_object_path": f"registered/{number}.pdf",
            "preview_bucket": None,
            "preview_object_path": None,
            "engine_version": "afa-book-binding-test-v1",
            "worker_id": "worker-structural-test",
            "attempt_count": 1,
            "queued_at": now - timedelta(seconds=1),
            "lease_expires_at": now + timedelta(seconds=120),
            "coverage_tiers": [],
        }
    )


class QueueGateway:
    def __init__(self, jobs: list[ClaimContext]) -> None:
        self.jobs = deque(jobs)
        self.claimed: list[UUID] = []
        self.owners: dict[UUID, str] = {}
        self.claim_calls = 0
        self.renewals = 0
        self.lock = threading.Lock()

    def recover_stale_analyses(self, _max_attempts: int) -> RecoveryResult:
        return RecoveryResult(requeued=0, failed=0, canceled_submission_ids=[])

    def claim_next_analysis(self, worker_id: str, _engine: str, workload: str, _lease: int, _attempts: int):
        with self.lock:
            self.claim_calls += 1
            if workload != "document" or not self.jobs:
                return None
            context = self.jobs.popleft().model_copy(update={"worker_id": worker_id})
            self.claimed.append(context.analysis_id)
            self.owners[context.analysis_id] = worker_id
            return context

    def claim_event(self, event, worker_id, settings):
        with self.lock:
            self.claim_calls += 1
            selected = next((c for c in self.jobs if c.analysis_id == event.analysis_id), None)
            if selected is None: return "settled", None
            self.jobs.remove(selected)
            context = selected.model_copy(update={"worker_id": worker_id})
            self.claimed.append(context.analysis_id)
            self.owners[context.analysis_id] = worker_id
            return "claimed", context

    def continue_dispatch(self, _event, _settings):
        return None

    def renew_analysis_lease(self, _analysis_id: UUID, _worker_id: str, _lease: int) -> bool:
        self.renewals += 1
        return True

    def release_analysis(self, _analysis_id: UUID, _worker_id: str) -> ReleaseResult:
        return ReleaseResult(released=True, canceled_submission_id=None)

    def finalize_canceled_submission(self, _submission_id: UUID) -> None:
        return None


class BoundedOrchestrator:
    def __init__(self, expected_jobs: int | None = None) -> None:
        self.active = 0
        self.maximum_active = 0
        self.processed: list[UUID] = []
        self.expected_jobs = expected_jobs
        self.drained = threading.Event()
        self.lock = threading.Lock()

    def execute_claimed(self, context: ClaimContext, should_stop) -> AnalyzeResponse:
        with self.lock:
            self.active += 1
            self.maximum_active = max(self.maximum_active, self.active)
        try:
            if should_stop():
                raise AssertionError("worker stopped before the structural drain")
            time.sleep(0.005)
            with self.lock:
                self.processed.append(context.analysis_id)
                if (
                    self.expected_jobs is not None
                    and len(self.processed) >= self.expected_jobs
                ):
                    self.drained.set()
            return AnalyzeResponse(
                file_id=context.file_id,
                analysis_id=context.analysis_id,
                service_code=context.service_code,
                status=AnalyzeOutcome.COMPLETED,
            )
        finally:
            with self.lock:
                self.active -= 1


class LeaseAwareGateway(QueueGateway):
    def __init__(self, job: ClaimContext, lease_window: float) -> None:
        super().__init__([job])
        self.lease_window = lease_window
        self.lease_deadline = 0.0
        self.expired_recoveries = 0
        self.finished = threading.Event()
        self.first_renewal = threading.Event()
        self.completed = threading.Event()
        self.attempt_count = job.attempt_count
        self.initial_lease_deadline = 0.0

    def claim_next_analysis(
        self,
        worker_id: str,
        engine: str,
        workload: str,
        lease: int,
        attempts: int,
    ) -> ClaimContext | None:
        context = super().claim_next_analysis(
            worker_id, engine, workload, lease, attempts
        )
        if context is not None:
            self.lease_deadline = time.monotonic() + self.lease_window
            self.initial_lease_deadline = self.lease_deadline
        return context

    def claim_event(self, event, worker_id, settings):
        context = self.claim_next_analysis(worker_id, settings.swiftpress_afa_engine_version,
            "document", settings.swiftpress_afa_lease_seconds, settings.swiftpress_afa_max_attempts)
        return ("claimed", context) if context is not None else ("settled", None)

    def renew_analysis_lease(
        self, analysis_id: UUID, worker_id: str, _lease: int
    ) -> bool:
        if self.owners.get(analysis_id) != worker_id:
            return False
        self.renewals += 1
        self.lease_deadline = time.monotonic() + self.lease_window
        self.first_renewal.set()
        return True

    def recover_stale_analyses(self, _max_attempts: int) -> RecoveryResult:
        if (
            self.lease_deadline
            and not self.finished.is_set()
            and time.monotonic() >= self.lease_deadline
        ):
            self.expired_recoveries += 1
        return RecoveryResult(requeued=0, failed=0, canceled_submission_ids=[])

    def is_cancellation_requested(self, _analysis_id: UUID) -> bool:
        return False

    def complete_analysis(
        self, analysis_id: UUID, worker_id: str, _result: ProcessorResult
    ) -> UUID:
        assert self.owners.get(analysis_id) == worker_id
        self.finished.set()
        self.completed.set()
        return analysis_id


class LeaseHoldingProcessor:
    requires_artifact = False

    def __init__(self, gateway: LeaseAwareGateway) -> None:
        self.gateway = gateway
        self.started = threading.Event()
        self.returned = threading.Event()

    def process(
        self, context: ClaimContext, artifact=None, cancellation_checkpoint=None
    ) -> ProcessorResult:
        assert artifact is None
        self.started.set()
        assert self.gateway.first_renewal.wait(0.5)
        assert not self.gateway.finished.is_set()
        time.sleep(0.05)
        cancellation_checkpoint()
        self.returned.set()
        return ProcessorResult(
            total_pages=context.page_count,
            summary={},
            page_results=[],
        )


def test_one_hundred_durable_jobs_drain_with_four_bounded_consumers(settings) -> None:
    async def scenario() -> tuple[QueueGateway, BoundedOrchestrator]:
        gateway = QueueGateway([claim(number) for number in range(100)])
        orchestrator = BoundedOrchestrator(expected_jobs=100)
        configured = settings.model_copy(
            update={
                "swiftpress_afa_max_active_analyses": 4,
                "swiftpress_afa_max_active_book_binding_analyses": 1,
                "swiftpress_afa_poll_interval_seconds": 0.25,
            }
        )
        worker = DurableAnalysisWorker(
            gateway, orchestrator, configured, worker_id="worker-structural-test", transport=MemoryBus(gateway.jobs)  # type: ignore[arg-type]
        )
        await worker.start()
        drained = await asyncio.to_thread(orchestrator.drained.wait, 10.0)
        await worker.stop()
        assert drained, "durable worker stopped making progress before draining 100 jobs"
        return gateway, orchestrator

    gateway, orchestrator = asyncio.run(scenario())

    assert len(gateway.claimed) == 100
    assert len(set(gateway.claimed)) == 100
    assert len(orchestrator.processed) == 100
    assert len(set(orchestrator.processed)) == 100
    assert orchestrator.maximum_active <= 4


def test_idle_worker_never_calls_supabase_for_job_discovery(settings) -> None:
    async def scenario() -> QueueGateway:
        gateway = QueueGateway([])
        worker = DurableAnalysisWorker(
            gateway,
            BoundedOrchestrator(),
            settings.model_copy(update={"swiftpress_afa_poll_interval_seconds": 0.25}),
            worker_id="worker-idle-test", transport=MemoryBus(),
        )  # type: ignore[arg-type]
        await worker.start()
        await asyncio.sleep(0.55)
        await worker.stop()
        return gateway

    gateway = asyncio.run(scenario())
    assert gateway.claim_calls == 0


def test_two_worker_identities_consume_independent_claims(settings) -> None:
    async def scenario() -> QueueGateway:
        gateway = QueueGateway([claim(number) for number in range(20)])
        configured = settings.model_copy(
            update={
                "swiftpress_afa_max_active_analyses": 1,
                "swiftpress_afa_max_active_book_binding_analyses": 1,
                "swiftpress_afa_poll_interval_seconds": 0.25,
            }
        )
        bus = MemoryBus(gateway.jobs)
        first = DurableAnalysisWorker(
            gateway, BoundedOrchestrator(), configured, worker_id="worker-a", transport=bus  # type: ignore[arg-type]
        )
        second = DurableAnalysisWorker(
            gateway, BoundedOrchestrator(), configured, worker_id="worker-b", transport=bus  # type: ignore[arg-type]
        )
        await first.start()
        await second.start()
        for _ in range(200):
            if len(gateway.claimed) == 20:
                break
            await asyncio.sleep(0.02)
        await asyncio.gather(first.stop(), second.stop())
        return gateway

    gateway = asyncio.run(scenario())
    assert len(set(gateway.claimed)) == 20
    assert set(gateway.owners.values()) == {"worker-a", "worker-b"}


def test_heartbeat_renews_owned_attempt_independently() -> None:
    gateway = QueueGateway([])
    configured = SimpleNamespace(
        swiftpress_afa_heartbeat_seconds=0.01,
        swiftpress_afa_lease_seconds=120,
    )
    worker = DurableAnalysisWorker(
        gateway,
        BoundedOrchestrator(),
        configured,  # type: ignore[arg-type]
        worker_id="worker-heartbeat-test",
    )
    stop = threading.Event()
    lease_lost = threading.Event()
    started = threading.Event()
    heartbeat = worker._heartbeat_executor.submit(
        worker._heartbeat_loop, claim(1), lease_lost, stop, started
    )
    assert started.wait(1.0)
    time.sleep(0.08)
    stop.set()
    heartbeat.result(timeout=1.0)
    worker._heartbeat_executor.shutdown(wait=True)
    worker._processor_executor.shutdown(wait=True)
    assert gateway.renewals >= 2
    assert not lease_lost.is_set()


def test_blocking_analysis_keeps_lease_valid_until_completion(settings) -> None:
    async def scenario() -> tuple[LeaseAwareGateway, LeaseHoldingProcessor]:
        gateway = LeaseAwareGateway(claim(1), lease_window=0.03)
        processor = LeaseHoldingProcessor(gateway)
        orchestrator = AnalysisOrchestrator(
            gateway,
            settings,
            {"bw_print": processor},
        )
        configured = settings.model_copy(
            update={
                "swiftpress_afa_heartbeat_seconds": 0.01,
                "swiftpress_afa_poll_interval_seconds": 0.01,
            }
        )
        worker = DurableAnalysisWorker(
            gateway,
            orchestrator,
            configured,
            worker_id="worker-blocking-heartbeat-test", transport=MemoryBus([claim(1)]),
        )  # type: ignore[arg-type]
        await worker.start()
        assert await asyncio.to_thread(processor.started.wait, 1.0)
        assert await asyncio.to_thread(gateway.completed.wait, 1.0)
        await worker.stop()
        return gateway, processor

    gateway, processor = asyncio.run(scenario())
    assert gateway.renewals >= 3
    assert gateway.lease_deadline > gateway.initial_lease_deadline
    assert gateway.expired_recoveries == 0
    assert gateway.attempt_count == 1
    assert processor.returned.is_set()


def test_heartbeat_uses_dedicated_capacity_when_default_executor_is_busy() -> None:
    async def scenario() -> tuple[QueueGateway, threading.Event]:
        gateway = QueueGateway([])
        configured = SimpleNamespace(
            swiftpress_afa_heartbeat_seconds=0.01,
            swiftpress_afa_lease_seconds=120,
            swiftpress_afa_max_active_analyses=1,
            swiftpress_afa_max_active_book_binding_analyses=1,
        )
        worker = DurableAnalysisWorker(
            gateway,
            BoundedOrchestrator(),
            configured,  # type: ignore[arg-type]
            worker_id="worker-dedicated-heartbeat-test",
        )
        shared_executor = ThreadPoolExecutor(max_workers=1)
        asyncio.get_running_loop().set_default_executor(shared_executor)
        shared_started = threading.Event()
        shared_release = threading.Event()

        def occupy_shared_executor() -> None:
            shared_started.set()
            shared_release.wait()

        shared_future = asyncio.get_running_loop().run_in_executor(
            shared_executor, occupy_shared_executor
        )
        assert shared_started.wait(1.0)
        stop = threading.Event()
        lease_lost = threading.Event()
        started = threading.Event()
        try:
            heartbeat = worker._heartbeat_executor.submit(
                worker._heartbeat_loop, claim(1), lease_lost, stop, started
            )
            assert started.wait(1.0)
            await asyncio.sleep(0.08)
            stop.set()
            heartbeat.result(timeout=1.0)
        finally:
            shared_release.set()
            await shared_future
            worker._heartbeat_executor.shutdown(wait=True)
            worker._processor_executor.shutdown(wait=True)
        return gateway, lease_lost

    gateway, lease_lost = asyncio.run(scenario())
    assert gateway.renewals >= 2
    assert not lease_lost.is_set()


def test_heartbeat_ownership_loss_remains_fail_closed() -> None:
    class LeaseLosingGateway(QueueGateway):
        def renew_analysis_lease(self, *_args: object) -> bool:
            return False

    async def scenario() -> threading.Event:
        gateway = LeaseLosingGateway([])
        configured = SimpleNamespace(
            swiftpress_afa_heartbeat_seconds=0.01,
            swiftpress_afa_lease_seconds=120,
            swiftpress_afa_max_active_analyses=1,
            swiftpress_afa_max_active_book_binding_analyses=1,
        )
        worker = DurableAnalysisWorker(
            gateway,
            BoundedOrchestrator(),
            configured,  # type: ignore[arg-type]
            worker_id="worker-lost-lease-test",
        )
        stop = threading.Event()
        lease_lost = threading.Event()
        started = threading.Event()
        heartbeat = worker._heartbeat_executor.submit(
            worker._heartbeat_loop, claim(1), lease_lost, stop, started
        )
        assert started.wait(1.0)
        heartbeat.result(timeout=0.5)
        worker._heartbeat_executor.shutdown(wait=True)
        worker._processor_executor.shutdown(wait=True)
        return lease_lost

    assert asyncio.run(scenario()).is_set()


def test_heartbeat_terminal_stop_wins_in_flight_renewal() -> None:
    renewal_started = threading.Event()
    renewal_release = threading.Event()

    class CompletingGateway(QueueGateway):
        def renew_analysis_lease(self, *_args: object) -> bool:
            renewal_started.set()
            renewal_release.wait()
            return False

    gateway = CompletingGateway([])
    configured = SimpleNamespace(
        swiftpress_afa_heartbeat_seconds=0.01,
        swiftpress_afa_lease_seconds=120,
    )
    worker = DurableAnalysisWorker(
        gateway,
        BoundedOrchestrator(),
        configured,  # type: ignore[arg-type]
        worker_id="worker-terminal-heartbeat-test",
    )
    stop = threading.Event()
    lease_lost = threading.Event()
    started = threading.Event()
    heartbeat = worker._heartbeat_executor.submit(
        worker._heartbeat_loop, claim(1), lease_lost, stop, started
    )
    assert started.wait(1.0)
    assert renewal_started.wait(1.0)
    stop.set()
    renewal_release.set()
    heartbeat.result(timeout=1.0)
    worker._heartbeat_executor.shutdown(wait=True)
    worker._processor_executor.shutdown(wait=True)
    assert not lease_lost.is_set()


# MR-02: the post-claim policy failure must return from a fill cycle without
# handing unsafe work to a processor or reclaiming the released row immediately.
@pytest.mark.parametrize("guest", [False, True])
@pytest.mark.parametrize("release_available", [False, True])
def test_policy_blocked_claim_is_released_once_without_processing_or_fill_loop(settings, guest, release_available, caplog):
    async def scenario():
        subject, client, release_rpc = setup_claim(settings, guest=guest)
        payload = client.responses["claim_next_guest_file_analysis_lane" if guest else "claim_next_registered_customer_file_analysis_lane"]
        client.responses["claim_file_analysis_event"] = {"state": "claimed", "audience": "guest" if guest else "registered", "claim": payload}
        client.responses["get_file_analyzer_colored_commercial_policy"] = None
        if not release_available:
            client.errors[release_rpc] = RuntimeError("backend offline")
        orchestrator = BoundedOrchestrator()
        worker = DurableAnalysisWorker(subject, orchestrator, settings, worker_id="worker-test", workload_class="general")
        try:
            bus = MemoryBus()
            event = DispatchEvent(analysis_id=ANALYSIS_ID, event_id=UUID(int=500), lane="general")
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver, event.model_dump_json())
            assert not worker._active
            assert not orchestrator.processed
            assert sum(name == release_rpc for name, _ in client.calls) == 1
            assert sum(name == "get_file_analyzer_colored_commercial_policy" for name, _ in client.calls) == 1
            assert sum(name == "claim_file_analysis_event" for name, _ in client.calls) == 1
            assert not subject._guest_analysis_ids
        finally:
            await worker.stop()
        return client

    asyncio.run(scenario())
    record = next(record for record in caplog.records if record.message == "Colored policy blocked claimed analysis")
    assert record.released == release_available
    assert record.lease_recovery_pending == (not release_available)


@pytest.mark.parametrize("guest", [False, True])
def test_valid_colored_policy_claim_keeps_normal_heartbeat_and_owned_completion(settings, guest):
    async def scenario():
        subject, client, release_rpc = setup_claim(settings, guest=guest)
        payload = client.responses["claim_next_guest_file_analysis_lane" if guest else "claim_next_registered_customer_file_analysis_lane"]
        client.responses["claim_file_analysis_event"] = {"state": "claimed", "audience": "guest" if guest else "registered", "claim": payload}
        client.responses["get_file_analyzer_colored_commercial_policy"] = POLICY
        client.responses["renew_registered_customer_file_analysis_lease"] = True
        client.responses["is_registered_customer_analysis_cancellation_requested"] = False
        completion = "complete_guest_file_analysis_attempt" if guest else "complete_registered_customer_file_analysis_attempt"
        if guest:
            error = RuntimeError("not registered")
            error.code = "P0002"
            client.errors["complete_registered_customer_file_analysis_attempt"] = error
        client.responses[completion] = str(ANALYSIS_ID)

        class Processor:
            requires_artifact = False
            calls = 0

            def process(self, context, artifact=None, cancellation_checkpoint=None):
                self.calls += 1
                assert context.colored_commercial_policy == POLICY
                deadline = time.monotonic() + 1.0
                while not any(name == "renew_registered_customer_file_analysis_lease" for name, _ in client.calls):
                    assert time.monotonic() < deadline, "owned heartbeat did not start"
                    time.sleep(0.005)
                cancellation_checkpoint()
                return ProcessorResult(total_pages=7, summary={}, page_results=[])

        processor = Processor()
        orchestrator = AnalysisOrchestrator(subject, settings, {"colored_print": processor})
        configured = settings.model_copy(update={"swiftpress_afa_heartbeat_seconds": 0.01})
        worker = DurableAnalysisWorker(subject, orchestrator, configured, worker_id="worker-test", workload_class="general")
        try:
            bus = MemoryBus()
            event = DispatchEvent(analysis_id=ANALYSIS_ID, event_id=UUID(int=500), lane="general")
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver, event.model_dump_json())
            assert bus.completed
            assert processor.calls == 1
            owned = [(name, params) for name, params in client.calls if name in ("renew_registered_customer_file_analysis_lease", completion)]
            assert {name for name, _ in owned} == {"renew_registered_customer_file_analysis_lease", completion}
            assert all(params["p_worker_id"] == "worker-test" and params["p_analysis_id"] == str(ANALYSIS_ID) for _, params in owned)
            assert not any(name == release_rpc for name, _ in client.calls)
            assert not subject._guest_analysis_ids
        finally:
            await worker.stop()

    asyncio.run(scenario())
