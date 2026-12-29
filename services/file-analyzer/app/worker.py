from __future__ import annotations

import asyncio
import logging
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from functools import partial
from uuid import UUID, uuid4

from httpx import ConnectError, ConnectTimeout

from .models import ClaimContext
from .orchestrator import AnalysisOrchestrator, WorkerStopping
from .settings import Settings
from .dispatch import DispatchEvent
from .service_bus import ServiceBusTransport
from .models import AnalyzeOutcome
from pydantic import ValidationError
from .supabase_gateway import GatewayUnavailable, SupabaseGateway


LOGGER = logging.getLogger("swiftpress.file_analyzer.worker")


class DurableAnalysisWorker:
    """One event-consuming document execution per independent process."""

    def __init__(
        self,
        gateway: SupabaseGateway,
        orchestrator: AnalysisOrchestrator,
        settings: Settings,
        worker_id: str | None = None,
        workload_class: str = "general",
        transport=None,
    ) -> None:
        if workload_class not in {"interactive", "general"}:
            raise ValueError("unsupported analyzer workload class")
        self.worker_id = worker_id or f"worker-{uuid4()}"
        self.workload_class = workload_class
        self._transport = transport or ServiceBusTransport(settings)
        self._gateway = gateway
        self._connection_failures = 0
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
        # Only Service Bus reconnects while idle. Never discover database jobs
        # or stale leases here. Request-driven reconciliation owns recovery.
        while not self._stop.is_set():
            try:
                async with self._transport.receiver(self.workload_class) as receiver:
                    while not self._stop.is_set():
                        message = await receiver.receive()
                        if message is not None:
                            await self._handle_message(receiver, message)
            except Exception:
                LOGGER.warning("Service Bus receiver unavailable", extra={"worker_id": self.worker_id})
                try:
                    await asyncio.wait_for(self._stop.wait(), timeout=5)
                except TimeoutError:
                    pass

    async def _handle_message(self, receiver, message) -> None:
        rejection = "invalid_schema"
        try:
            body = message if isinstance(message, str) else b"".join(message.body)
            if len(body) > 1024:
                rejection = "oversized_payload"
                raise ValueError("dispatch message exceeds bound")
            event = DispatchEvent.model_validate_json(body)
            if event.lane != self.workload_class:
                rejection = "wrong_lane"
                raise ValueError("wrong dispatch lane")
        except (ValidationError, ValueError, TypeError):
            LOGGER.warning("dispatch contract rejected", extra={"failure_category": rejection, "worker_id": self.worker_id})
            await receiver.dead_letter(message)
            return
        lock_lost = threading.Event()
        async def lost(_message, _error):
            lock_lost.set()
        receiver.renew(message, lost)
        try:
            claim_state, context = await asyncio.to_thread(
                self._gateway.claim_event, event, self.worker_id, self._settings)
            self._connection_failures = 0
            if lock_lost.is_set():
                # A claim may already have committed. Its lease remains final
                # authority; request-driven recovery reconciles any stale owner.
                return
            if claim_state == "invalid":
                LOGGER.warning("dispatch contract rejected", extra={"failure_category": "database_identity_rejected", "event_id": str(event.event_id), "worker_id": self.worker_id})
                await receiver.dead_letter(message)
                return
            if claim_state == "parked":
                await receiver.complete(message)
                return
            if claim_state == "settled":
                await self._dispatch_continuation(event)
                await receiver.complete(message)
                return
            if context is None:
                # Only short database transaction contention reaches this path.
                # Known sibling/live ownership is durably parked above.
                try:
                    await asyncio.wait_for(self._stop.wait(), timeout=5)
                except TimeoutError:
                    pass
                await receiver.abandon(message)
                return
            task = asyncio.create_task(self._consume(context, lock_lost))
            self._active[context.analysis_id] = (self.workload_class, task)
            try:
                outcome = await task
            finally:
                self._active.pop(context.analysis_id, None)
            continued = False
            if outcome is None or outcome.status is AnalyzeOutcome.COMPLETED:
                continued = await self._dispatch_continuation(event)
            if lock_lost.is_set():
                return
            if continued or (outcome is not None and outcome.status in {
                AnalyzeOutcome.COMPLETED, AnalyzeOutcome.FAILED, AnalyzeOutcome.CANCELED,
            }):
                await receiver.complete(message)
            else:
                await receiver.abandon(message)
        except GatewayUnavailable as error:
            LOGGER.warning("event claim unavailable", extra={"worker_id": self.worker_id})
            if not lock_lost.is_set():
                # Only shorten the delay for failures before a connection was
                # established. Redelivery still goes through the database claim.
                delay = 5.0
                if isinstance(error.__cause__, (ConnectError, ConnectTimeout)):
                    delay = min(5.0, 0.5 * 2 ** self._connection_failures)
                    self._connection_failures = min(4, self._connection_failures + 1)
                try:
                    await asyncio.wait_for(self._stop.wait(), timeout=delay)
                except TimeoutError:
                    pass
                if not lock_lost.is_set():
                    await receiver.abandon(message)

    async def _dispatch_continuation(self, event) -> bool:
        # One bounded database operation after verified completion/release (or
        # terminal redelivery). Publication precedes predecessor settlement.
        state = await asyncio.to_thread(self._gateway.continue_dispatch, event, self._settings)
        if state is None:
            return False
        await asyncio.to_thread(self._transport.publish, DispatchEvent(
            analysis_id=state.analysis_id, event_id=state.event_id, lane="general"))
        return True

    async def _consume(self, context: ClaimContext, message_lock_lost=None):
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
                    lambda: self._thread_stop.is_set() or lease_lost.is_set() or (message_lock_lost is not None and message_lock_lost.is_set()),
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
            return result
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
