from __future__ import annotations

import argparse
import asyncio
import logging
import json
import signal

from .orchestrator import AnalysisOrchestrator
from .settings import Settings
from .supabase_gateway import SupabaseGateway
from .worker import DurableAnalysisWorker


class WorkerLogFormatter(logging.Formatter):
    """Expose worker health fields without serializing credentials or RPC args."""
    def format(self, record):
        payload = {"level": record.levelname, "message": record.getMessage()}
        for field in ("worker_id", "analysis_id", "service_code", "attempt_count",
                      "outcome", "duration_seconds", "queue_wait_seconds", "released",
                      "operation", "failure_category", "duration_ms", "attempt", "event_id"):
            if hasattr(record, field):
                payload[field] = getattr(record, field)
        if record.exc_info and record.exc_info[0]:
            payload["exception_type"] = record.exc_info[0].__name__
        return json.dumps(payload)


async def run_worker_process(workload_class: str) -> None:
    """Run one process-local document consumer until the process is stopped."""
    settings = Settings()  # type: ignore[call-arg]
    if not (settings.swiftpress_afa_bus_namespace or settings.swiftpress_afa_bus_connection_string):
        raise ValueError("Event worker requires Service Bus configuration")
    gateway = SupabaseGateway(settings)
    worker = DurableAnalysisWorker(
        gateway,
        AnalysisOrchestrator(gateway, settings),
        settings,
        workload_class=workload_class,
    )
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for stop_signal in (signal.SIGINT, signal.SIGTERM):
        try:
            loop.add_signal_handler(stop_signal, stop.set)
        except NotImplementedError:  # pragma: no cover - Windows local runner
            pass

    await worker.start()
    try:
        await stop.wait()
    finally:
        await worker.stop()


def main() -> None:
    parser = argparse.ArgumentParser(description="SwiftPress durable AFA worker")
    parser.add_argument(
        "--lane",
        choices=("interactive", "general"),
        required=True,
        help="Authoritative PostgreSQL workload lane consumed by this process",
    )
    arguments = parser.parse_args()
    handler = logging.StreamHandler()
    handler.setFormatter(WorkerLogFormatter())
    logging.basicConfig(level=logging.INFO, handlers=[handler])
    asyncio.run(run_worker_process(arguments.lane))


if __name__ == "__main__":
    main()
