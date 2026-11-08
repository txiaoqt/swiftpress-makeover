from __future__ import annotations

import asyncio
import importlib.util
import json
import random
from pathlib import Path
from types import SimpleNamespace

import pytest

import app.worker as module
from app.models import RecoveryResult
from app.polling import IdleBackoff
from app.supabase_gateway import GatewayUnavailable, SupabaseGateway
from test_gateway import Client, claim_data
from test_worker import BoundedOrchestrator, QueueGateway, claim


def test_backoff_is_bounded_jittered_and_resets():
    backoff = IdleBackoff(2, 30)
    observed = [backoff.delay() for _ in range(50)]
    assert all(1.6 <= d <= 30 for d in observed)
    assert len(set(observed[-10:])) == 10
    backoff.reset()
    assert 1.6 <= backoff.delay() <= 2


@pytest.mark.parametrize('audience', ['registered', 'guest'])
def test_combined_claim_uses_one_request_and_preserves_release_routing(settings, audience):
    client = Client()
    client.errors.clear()
    client.responses['claim_next_file_analysis_lane'] = {'audience': audience, 'claim': claim_data()}
    gateway = SupabaseGateway(settings, client)
    context = gateway.claim_next_analysis('worker-test', 'engine', 'interactive', 120, 3, 10, 10485760)
    assert context is not None
    assert len(client.calls) == 1
    assert (context.analysis_id in gateway._guest_analysis_ids) == (audience == 'guest')


@pytest.mark.parametrize('code', ['57014', '42501', 'PGRST000', None])
def test_ambiguous_claim_error_never_falls_back_or_replays(settings, code):
    client = Client()
    error = RuntimeError('secret database details')
    error.code = code
    client.errors['claim_next_file_analysis_lane'] = error
    gateway = SupabaseGateway(settings, client)
    with pytest.raises(GatewayUnavailable):
        gateway.claim_next_analysis('worker-test', 'engine', 'general', 120, 3, 10, 10485760)
    assert len(client.calls) == 1


@pytest.mark.parametrize('payload', [{}, {'audience':'guest','claim':None}, {'audience':'staff','claim':{}}, {'audience':'guest','claim':{},'extra':1}])
def test_malformed_present_claim_never_uses_baseline(settings, payload):
    client = Client()
    client.errors.clear()
    client.responses['claim_next_file_analysis_lane'] = payload
    with pytest.raises(GatewayUnavailable):
        SupabaseGateway(settings, client).claim_next_analysis('worker-test','engine','general',120,3,10,10485760)
    assert len(client.calls) == 1


def test_absent_claim_contract_is_bounded_and_reprobed(settings, monkeypatch):
    clock = [0.0]
    monkeypatch.setattr('app.supabase_gateway.time.monotonic', lambda: clock[0])
    client = Client()
    gateway = SupabaseGateway(settings, client)
    for now in [0, 1, 59, 60]:
        clock[0] = now
        assert gateway.claim_next_analysis('worker-test','engine','general',120,3,10,10485760) is None
    assert sum(name=='claim_next_file_analysis_lane' for name,_ in client.calls) == 2


def test_idle_and_outage_never_trigger_database_discovery(settings):
    from dispatch_fakes import MemoryBus
    async def scenario():
        gateway = QueueGateway([])
        recovery_calls = []
        gateway.recover_stale_analyses = lambda *_: recovery_calls.append(True)
        bus = MemoryBus()
        worker = module.DurableAnalysisWorker(gateway, BoundedOrchestrator(), settings, transport=bus)
        await worker.start()
        await asyncio.sleep(0.1)
        await worker.stop()
        assert bus.receives > 0
        assert gateway.claim_calls == 0
        assert recovery_calls == []
    asyncio.run(scenario())


def test_arrival_without_notification_waits_until_request_redispatch(settings):
    from dispatch_fakes import MemoryBus
    async def scenario():
        gateway = QueueGateway([])
        orchestrator = BoundedOrchestrator(expected_jobs=3)
        bus = MemoryBus()
        worker = module.DurableAnalysisWorker(gateway, orchestrator, settings, transport=bus)
        await worker.start()
        await asyncio.sleep(0.05)
        jobs = [claim(1), claim(2), claim(3)]
        gateway.jobs.extend(jobs)
        await asyncio.sleep(0.05)
        assert not gateway.claimed
        # An explicit authorized request now publishes exact notifications.
        for job in jobs:
            from app.dispatch import DispatchEvent
            from uuid import UUID
            bus.publish(DispatchEvent(analysis_id=job.analysis_id,event_id=UUID(int=123),lane="general"))
        arrived = module.time.monotonic()
        assert await asyncio.to_thread(orchestrator.drained.wait, 1)
        await worker.stop()
        assert module.time.monotonic()-arrived < 0.5
        assert len(set(gateway.claimed)) == 3
    asyncio.run(scenario())
