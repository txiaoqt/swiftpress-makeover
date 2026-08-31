from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from typing import Any, TypeVar, cast
from uuid import UUID


T = TypeVar("T")


class AnalysisAdmission:
    """Process-local, keyed admission for CPU-heavy analysis work."""

    def __init__(self, maximum_active: int) -> None:
        if maximum_active < 1:
            raise ValueError("maximum active analyses must be positive")
        self._semaphore = asyncio.Semaphore(maximum_active)
        self._tasks: dict[UUID, asyncio.Task[Any]] = {}
        self._tasks_lock = asyncio.Lock()

    async def run(
        self,
        analysis_id: UUID,
        operation: Callable[[], Awaitable[T]],
        cancellation_check: Callable[[], Awaitable[bool]] | None = None,
        on_cancel: Callable[[], Awaitable[T]] | None = None,
    ) -> T:
        """Run one operation per analysis ID within the configured capacity."""
        async with self._tasks_lock:
            existing = self._tasks.get(analysis_id)
            if existing is None:
                task = asyncio.create_task(
                    self._run_registered(
                        analysis_id, operation, cancellation_check, on_cancel
                    )
                )
                self._tasks[analysis_id] = task
            else:
                task = cast(asyncio.Task[T], existing)

        # A caller cancellation must not cancel durable queued analysis work.
        return await asyncio.shield(task)

    async def _run_registered(
        self,
        analysis_id: UUID,
        operation: Callable[[], Awaitable[T]],
        cancellation_check: Callable[[], Awaitable[bool]] | None,
        on_cancel: Callable[[], Awaitable[T]] | None,
    ) -> T:
        try:
            if cancellation_check is None or on_cancel is None:
                async with self._semaphore:
                    return await operation()

            while True:
                if await cancellation_check():
                    return await on_cancel()
                try:
                    await asyncio.wait_for(self._semaphore.acquire(), timeout=0.25)
                    break
                except TimeoutError:
                    continue
            try:
                if await cancellation_check():
                    return await on_cancel()
                return await operation()
            finally:
                self._semaphore.release()
        finally:
            async with self._tasks_lock:
                if self._tasks.get(analysis_id) is asyncio.current_task():
                    self._tasks.pop(analysis_id, None)
