from __future__ import annotations

import asyncio
import logging
import random
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from functools import partial
from uuid import UUID, uuid4

from .models import ClaimContext
from .orchestrator import AnalysisOrchestrator, WorkerStopping
from .settings import Settings
from .polling import IdleBackoff
from .supabase_gateway import GatewayUnavailable, SupabaseGateway


LOGGER = logging.getLogger("swiftpress.file_analyzer.worker")


class DurableAnalysisWorker:
    """Bounded process-local consumers backed by the durable PostgreSQL queue."""

    def __init__(
        self,
        gateway: SupabaseGateway,
        orchestrator: AnalysisOrchestrator,
        settings: Settings,
        worker_id: str | None = None,
        workload_class: str = "document",
    ) -> None:
        if workload_class not in {"document", "interactive", "general"}:
            raise ValueError("unsupported analyzer workload class")
        self.worker_id = worker_id or f"worker-{uuid4()}"
        self.workload_class = workload_class
        self._gateway = gateway
        self._orchestrator = orchestrator
        self._settings = settings
        self._stop = asyncio.Event()
        self._capacity_available = asyncio.Event()
        self._thread_stop = threading.Event()
        self._scheduler: asyncio.Task[None] | None = None
        self._active: dict[UUID, tuple[str, asyncio.Task[None]]] = {}
        # Exactly one document executes in this interpreter. Deployment-level
        # concurrency comes from independent OS processes / replicas.
        self._processor_executor = ThreadPoolExecutor(
            max_workers=1,
            thread_name_prefix="swiftpress-analysis",
        )
        # Lease renewal must never wait behind document work or the event
        # loop's shared default executor. One worker owns at most one document,
        # so one dedicated control thread is sufficient and bounded.
        self._heartbeat_executor = ThreadPoolExecutor(
            max_workers=1,
            thread_name_prefix="swiftpress-heartbeat",
        )

    async def start(self) -> None:
        if self._scheduler is None:
            LOGGER.info("analyzer worker started", extra={"worker_id": self.worker_id})
            self._scheduler = asyncio.create_task(self._run(), name=self.worker_id)

    async def stop(self) -> None:
        self._thread_stop.set()
        self._stop.set()
        self._capacity_available.set()
        if self._scheduler is not None:
            await self._scheduler
            self._scheduler = None
        self._processor_executor.shutdown(wait=True, cancel_futures=False)
        self._heartbeat_executor.shutdown(wait=True, cancel_futures=False)
        LOGGER.info("analyzer worker stopped", extra={"worker_id": self.worker_id})

    async def _run(self) -> None:
        next_recovery = 0.0
        next_claim = 0.0
        backoff = IdleBackoff(
            self._settings.swiftpress_afa_poll_interval_seconds,
            self._settings.swiftpress_afa_idle_max_seconds,
        )
        while not self._stop.is_set():
            self._capacity_available.clear()
            now = time.monotonic()
            if now >= next_recovery:
                if await self._recover_stale():
                    backoff.reset()
                    next_claim = 0.0
                # Separate from both heartbeat and idle polling. Completion-based
                # deadlines prevent catch-up storms after a slow/outage response.
                next_recovery = time.monotonic() + random.uniform(
                    self._settings.swiftpress_afa_recovery_seconds * 0.8,
                    self._settings.swiftpress_afa_recovery_seconds,
                )

            if not self._active and time.monotonic() >= next_claim:
                if await self._fill_capacity(self.workload_class, 1):
                    backoff.reset()
                next_claim = time.monotonic() + backoff.delay()
            deadlines = [next_recovery]
            if not self._active:
                deadlines.append(next_claim)
            try:
                await asyncio.wait_for(
                    self._capacity_available.wait(),
                    timeout=max(0.001, min(deadlines) - time.monotonic()),
                )
                # A completed attempt makes capacity available immediately.
                backoff.reset()
                next_claim = 0.0
            except TimeoutError:
                pass

        active = [entry[1] for entry in self._active.values()]
        if active:
            await asyncio.gather(*active, return_exceptions=True)

    async def _fill_capacity(self, workload_class: str, limit: int) -> bool:
        claimed = False
        while not self._stop.is_set() and self._active_count(workload_class) < limit:
            try:
                claim_arguments: tuple[object, ...] = (
                    self.worker_id,
                    self._settings.swiftpress_afa_engine_version,
                    workload_class,
                    self._settings.swiftpress_afa_lease_seconds,
                    self._settings.swiftpress_afa_max_attempts,
                )
                if workload_class in {"interactive", "general"}:
                    claim_arguments += (
                        self._settings.swiftpress_afa_interactive_max_pages,
                        self._settings.swiftpress_afa_interactive_max_bytes,
                    )
                context = await asyncio.to_thread(
                    self._gateway.claim_next_analysis,
                    *claim_arguments,
                )
            except GatewayUnavailable:
                LOGGER.warning(
                    "durable analysis claim unavailable",
                    extra={"worker_id": self.worker_id, "workload_class": workload_class},
                )
                return claimed
            if context is None:
                return claimed
            claimed = True
            task = asyncio.create_task(
                self._consume(context), name=f"analysis-{context.analysis_id}"
            )
            self._active[context.analysis_id] = (workload_class, task)
            task.add_done_callback(
                lambda completed, analysis_id=context.analysis_id: self._task_done(
                    analysis_id, completed
                )
            )
        return claimed

    def _active_count(self, workload_class: str) -> int:
        return sum(1 for value in self._active.values() if value[0] == workload_class)

    def _task_done(self, analysis_id: UUID, completed: asyncio.Task[None]) -> None:
        self._active.pop(analysis_id, None)
        self._capacity_available.set()
        error = None if completed.cancelled() else completed.exception()
        if error is not None:
            LOGGER.error(
                "analysis attempt crashed",
                extra={
                    "worker_id": self.worker_id,
                    "analysis_id": str(analysis_id),
                },
                exc_info=(type(error), error, error.__traceback__),
            )

    async def _consume(self, context: ClaimContext) -> None:
        started = time.monotonic()
        lease_lost = threading.Event()
        heartbeat_stop = threading.Event()
        heartbeat_started = threading.Event()
        # submit() dispatches the control thread immediately. Waiting for its
        # startup acknowledgement before submitting the document task prevents
        # native analyzer work from capturing the interpreter first.
        heartbeat = self._heartbeat_executor.submit(
            self._heartbeat_loop,
            context,
            lease_lost,
            heartbeat_stop,
            heartbeat_started,
        )
        queue_wait = max(
            0.0, (datetime.now(timezone.utc) - context.queued_at).total_seconds()
        )
        LOGGER.info(
            "analysis claimed",
            extra={
                "worker_id": self.worker_id,
                "analysis_id": str(context.analysis_id),
                "service_code": context.service_code,
                "attempt_count": context.attempt_count,
                "queue_wait_seconds": round(queue_wait, 3),
                "active_attempts": len(self._active),
            },
        )
        try:
            if not heartbeat_started.wait(timeout=5.0):
                raise WorkerStopping("analysis heartbeat failed to start")
            LOGGER.info(
                "analysis heartbeat lifecycle started",
                extra={
                    "worker_id": self.worker_id,
                    "analysis_id": str(context.analysis_id),
                },
            )
            result = await asyncio.get_running_loop().run_in_executor(
                self._processor_executor,
                partial(
                    self._orchestrator.execute_claimed,
                    context,
                    lambda: self._thread_stop.is_set() or lease_lost.is_set(),
                ),
            )
            LOGGER.info(
                "analysis attempt finished",
                extra={
                    "worker_id": self.worker_id,
                    "analysis_id": str(context.analysis_id),
                    "service_code": context.service_code,
                    "outcome": result.status.value,
                    "duration_seconds": round(time.monotonic() - started, 3),
                },
            )
        except WorkerStopping:
            try:
                release = await asyncio.to_thread(
                    self._gateway.release_analysis,
                    context.analysis_id,
                    self.worker_id,
                )
            except GatewayUnavailable:
                release = None
            if release is not None and release.canceled_submission_id is not None:
                try:
                    await asyncio.to_thread(
                        self._gateway.finalize_canceled_submission,
                        release.canceled_submission_id,
                    )
                except GatewayUnavailable:
                    pass
            LOGGER.info(
                "analysis attempt stopped",
                extra={
                    "worker_id": self.worker_id,
                    "analysis_id": str(context.analysis_id),
                    "released": release.released if release is not None else False,
                },
            )
        except Exception:
            # Unknown infrastructure/process failures are never converted into
            # deterministic document failures. The lease expires and the
            # bounded recovery RPC decides whether to requeue or retire it.
            LOGGER.exception(
                "analysis attempt exited unexpectedly",
                extra={
                    "worker_id": self.worker_id,
                    "analysis_id": str(context.analysis_id),
                },
            )
        finally:
            heartbeat_stop.set()
            await asyncio.wrap_future(heartbeat)

    def _heartbeat_loop(
        self,
        context: ClaimContext,
        lease_lost: threading.Event,
        heartbeat_stop: threading.Event,
        heartbeat_started: threading.Event,
    ) -> None:
        heartbeat_started.set()
        while not heartbeat_stop.wait(
            self._settings.swiftpress_afa_heartbeat_seconds
        ):
            try:
                renewed = self._gateway.renew_analysis_lease(
                    context.analysis_id,
                    self.worker_id,
                    self._settings.swiftpress_afa_lease_seconds,
                )
            except GatewayUnavailable:
                LOGGER.warning(
                    "analysis lease renewal unavailable",
                    extra={
                        "worker_id": self.worker_id,
                        "analysis_id": str(context.analysis_id),
                    },
                )
                continue
            if not renewed:
                # Completion/release clears database ownership. If shutdown
                # won while this renewal was in flight, that is the expected
                # terminal lifecycle rather than a lost-live-lease event.
                if heartbeat_stop.is_set():
                    return
                lease_lost.set()
                LOGGER.warning(
                    "analysis lease ownership lost",
                    extra={
                        "worker_id": self.worker_id,
                        "analysis_id": str(context.analysis_id),
                    },
                )
                return

    async def _recover_stale(self) -> bool:
        try:
            recovered = await asyncio.to_thread(
                self._gateway.recover_stale_analyses,
                self._settings.swiftpress_afa_max_attempts,
            )
        except GatewayUnavailable:
            LOGGER.warning(
                "stale analysis recovery unavailable",
                extra={"worker_id": self.worker_id},
            )
            return False
        for submission_id in recovered.canceled_submission_ids:
            try:
                await asyncio.to_thread(
                    self._gateway.finalize_canceled_submission, submission_id
                )
            except GatewayUnavailable:
                LOGGER.warning(
                    "canceled analysis cleanup remains pending",
                    extra={
                        "worker_id": self.worker_id,
                        "submission_id": str(submission_id),
                    },
                )
        if recovered.requeued or recovered.failed:
            LOGGER.warning(
                "stale analysis ownership recovered",
                extra={
                    "worker_id": self.worker_id,
                    "requeued": recovered.requeued,
                    "failed": recovered.failed,
                },
            )
        return bool(recovered.requeued)
