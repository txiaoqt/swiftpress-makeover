"""Deterministic in-memory broker for event scheduling tests (no Azure I/O)."""
import asyncio
from collections import deque
from contextlib import asynccontextmanager
from uuid import UUID
from app.dispatch import DispatchEvent

class MemoryBus:
    def __init__(self, contexts=()):
        self.queues = {lane: deque() for lane in ("interactive", "general")}
        self.completed, self.abandoned, self.dead = [], [], []
        self.receives = 0
        self.lock_failure = None
        for context in contexts:
            self.publish(DispatchEvent(analysis_id=context.analysis_id,
                event_id=UUID(int=context.analysis_id.int+90000), lane="general"))
    def publish(self, event):
        self.queues[event.lane].append(event.model_dump_json())
    @asynccontextmanager
    async def receiver(self, lane):
        bus = self
        class Receiver:
            async def receive(self):
                bus.receives += 1
                if bus.queues[lane]: return bus.queues[lane].popleft()
                await asyncio.sleep(0.005)
                return None
            def renew(self, message, callback):
                if bus.lock_failure is not None:
                    bus.lock_failure.append(callback)
            async def complete(self, message): bus.completed.append(message)
            async def abandon(self, message): bus.abandoned.append(message)
            async def dead_letter(self, message): bus.dead.append(message)
        yield Receiver()
