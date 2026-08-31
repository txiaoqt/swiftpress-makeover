from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from uuid import UUID

import pytest

from app.admission import AnalysisAdmission


ANALYSIS_ONE = UUID("00000000-0000-0000-0000-000000000801")
ANALYSIS_TWO = UUID("00000000-0000-0000-0000-000000000802")


def run(scenario: Callable[[], Awaitable[None]]) -> None:
    asyncio.run(scenario())


def test_active_limit_and_queued_to_processing_order() -> None:
    async def scenario() -> None:
        admission = AnalysisAdmission(1)
        first_started = asyncio.Event()
        second_started = asyncio.Event()
        release_first = asyncio.Event()
        states = {ANALYSIS_ONE: "queued", ANALYSIS_TWO: "queued"}
        active = 0
        maximum_observed = 0

        async def operation(
            analysis_id: UUID,
            started: asyncio.Event,
            release: asyncio.Event | None = None,
        ) -> str:
            nonlocal active, maximum_observed
            states[analysis_id] = "processing"
            active += 1
            maximum_observed = max(maximum_observed, active)
            started.set()
            try:
                if release is not None:
                    await release.wait()
                return "completed"
            finally:
                active -= 1
                states[analysis_id] = "completed"

        first = asyncio.create_task(
            admission.run(
                ANALYSIS_ONE,
                lambda: operation(ANALYSIS_ONE, first_started, release_first),
            )
        )
        await first_started.wait()
        second = asyncio.create_task(
            admission.run(
                ANALYSIS_TWO,
                lambda: operation(ANALYSIS_TWO, second_started),
            )
        )
        await asyncio.sleep(0)

        assert states[ANALYSIS_ONE] == "processing"
        assert states[ANALYSIS_TWO] == "queued"
        assert not second_started.is_set()
        assert maximum_observed == 1

        release_first.set()
        assert await first == "completed"
        assert await second == "completed"
        assert second_started.is_set()
        assert maximum_observed == 1

    run(scenario)


def test_slot_is_released_when_admitted_operation_fails() -> None:
    async def scenario() -> None:
        admission = AnalysisAdmission(1)
        first_started = asyncio.Event()
        release_first = asyncio.Event()
        second_started = asyncio.Event()

        async def failing() -> None:
            first_started.set()
            await release_first.wait()
            raise RuntimeError("controlled failure")

        async def succeeding() -> str:
            second_started.set()
            return "completed"

        first = asyncio.create_task(admission.run(ANALYSIS_ONE, failing))
        await first_started.wait()
        second = asyncio.create_task(admission.run(ANALYSIS_TWO, succeeding))
        await asyncio.sleep(0)
        assert not second_started.is_set()

        release_first.set()
        with pytest.raises(RuntimeError, match="controlled failure"):
            await first
        assert await second == "completed"
        assert second_started.is_set()

    run(scenario)


def test_duplicate_analysis_requests_share_one_cpu_operation() -> None:
    async def scenario() -> None:
        admission = AnalysisAdmission(2)
        started = asyncio.Event()
        release = asyncio.Event()
        executions = 0

        async def operation() -> str:
            nonlocal executions
            executions += 1
            started.set()
            await release.wait()
            return "completed"

        first = asyncio.create_task(admission.run(ANALYSIS_ONE, operation))
        await started.wait()
        duplicate = asyncio.create_task(admission.run(ANALYSIS_ONE, operation))
        await asyncio.sleep(0)
        assert executions == 1

        release.set()
        assert await asyncio.gather(first, duplicate) == ["completed", "completed"]
        assert executions == 1

    run(scenario)


def test_cancelled_waiter_does_not_cancel_durable_analysis_task() -> None:
    async def scenario() -> None:
        admission = AnalysisAdmission(1)
        started = asyncio.Event()
        release = asyncio.Event()
        completed = asyncio.Event()

        async def operation() -> str:
            started.set()
            await release.wait()
            completed.set()
            return "completed"

        caller = asyncio.create_task(admission.run(ANALYSIS_ONE, operation))
        await started.wait()
        caller.cancel()
        with pytest.raises(asyncio.CancelledError):
            await caller

        release.set()
        await completed.wait()

    run(scenario)


def test_authoritatively_canceled_waiting_task_retires_without_admission() -> None:
    async def scenario() -> None:
        admission = AnalysisAdmission(1)
        first_started = asyncio.Event()
        release_first = asyncio.Event()
        canceled = False
        second_executed = False

        async def first_operation() -> str:
            first_started.set()
            await release_first.wait()
            return "completed"

        async def second_operation() -> str:
            nonlocal second_executed
            second_executed = True
            return "completed"

        async def cancellation_check() -> bool:
            return canceled

        first = asyncio.create_task(admission.run(ANALYSIS_ONE, first_operation))
        await first_started.wait()
        second = asyncio.create_task(
            admission.run(
                ANALYSIS_TWO,
                second_operation,
                cancellation_check=cancellation_check,
                on_cancel=lambda: asyncio.sleep(0, result="canceled"),
            )
        )
        canceled = True
        assert await asyncio.wait_for(second, timeout=1) == "canceled"
        assert second_executed is False
        release_first.set()
        assert await first == "completed"

    run(scenario)
