from __future__ import annotations

import argparse
import asyncio
import logging
import signal

from .orchestrator import AnalysisOrchestrator
from .settings import Settings
from .supabase_gateway import SupabaseGateway
from .worker import DurableAnalysisWorker


async def run_worker_process(workload_class: str) -> None:
    """Run one process-local document consumer until the process is stopped."""
    settings = Settings()  # type: ignore[call-arg]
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
    logging.basicConfig(level=logging.INFO)
    asyncio.run(run_worker_process(arguments.lane))


if __name__ == "__main__":
    main()
