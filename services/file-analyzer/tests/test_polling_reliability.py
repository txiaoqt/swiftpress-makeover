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


def simulate(monkeypatch, worker_class, base, horizon, seed, *, outage=False):
    clock = [0.0]
    random.seed(seed)
    class Gateway:
        claims = []
        recoveries = []
        def claim_next_analysis(self, *_):
            self.claims.append(clock[0])
            if outage:
                raise GatewayUnavailable('synthetic outage')
            return None
        def recover_stale_analyses(self, *_):
            self.recoveries.append(clock[0])
            if outage:
                raise GatewayUnavailable('synthetic outage')
            return RecoveryResult(requeued=0, failed=0, canceled_submission_ids=[])
    gateway = Gateway()
    configured = SimpleNamespace(swiftpress_afa_poll_interval_seconds=base, swiftpress_afa_idle_max_seconds=30,
        swiftpress_afa_heartbeat_seconds=30, swiftpress_afa_recovery_seconds=60,
        swiftpress_afa_engine_version='synthetic', swiftpress_afa_lease_seconds=120,
        swiftpress_afa_max_attempts=3, swiftpress_afa_interactive_max_pages=10,
        swiftpress_afa_interactive_max_bytes=10485760)
    worker = worker_class(gateway, BoundedOrchestrator(), configured, workload_class='interactive')
    async def direct(fn, *args):
        return fn(*args)
    async def wait(awaitable, timeout):
        awaitable.close()
        clock[0] += timeout
        if clock[0] >= horizon:
            worker._stop.set()
        raise TimeoutError
    with monkeypatch.context() as patch:
        patch.setattr(module.time, 'monotonic', lambda: clock[0])
        patch.setattr(module.asyncio, 'to_thread', direct)
        patch.setattr(module.asyncio, 'wait_for', wait)
        asyncio.run(worker._run())
    worker._processor_executor.shutdown()
    worker._heartbeat_executor.shutdown()
    return gateway


def test_day_long_actual_schedulers_reduce_requests_and_bound_latencies(monkeypatch):
    # Run both real scheduler implementations with a virtual monotonic clock.
    baseline = Path('/evidence/worker-before.py')
    if not baseline.exists():
        pytest.skip('baseline source mount needed for measured before/after replay')
    spec = importlib.util.spec_from_file_location('app.worker_before', baseline)
    previous = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(previous)
    results = []
    for base in [15, 30]:
        old = simulate(monkeypatch, previous.DurableAnalysisWorker, base, 86400, 1)
        for seed in [1, 2, 3, 4, 5]:
            new = simulate(monkeypatch, module.DurableAnalysisWorker, base, 86400, seed)
            gaps = [b-a for a,b in zip(new.claims, new.claims[1:])]
            recovery_gaps = [b-a for a,b in zip(new.recoveries,new.recoveries[1:])]
            # Arrival uniformly distributed in each gap: E(wait)=sum(gap²)/(2*sum(gap)).
            mean_wait = sum(g*g for g in gaps)/(2*sum(gaps))
            before = len(old.claims)*2+len(old.recoveries)
            after = len(new.claims)+len(new.recoveries)
            assert after < before*0.6
            assert max(gaps) <= 30.00001
            assert max(recovery_gaps) <= 60.00001
            results.append(dict(base=base,seed=seed,beforeRequests=before,afterRequests=after,
                claims=len(new.claims),recoveries=len(new.recoveries),maxPickupSeconds=max(gaps),
                meanPickupSeconds=mean_wait,maxRecoveryAfterLeaseExpirySeconds=max(recovery_gaps)))
    Path('/evidence/polling-metrics.json').write_text(json.dumps(results,indent=2)+'\n')


def test_outage_retry_jitter_remains_bounded(monkeypatch):
    first = simulate(monkeypatch,module.DurableAnalysisWorker,15,300,1,outage=True)
    second = simulate(monkeypatch,module.DurableAnalysisWorker,15,300,2,outage=True)
    assert len(first.claims) < 15
    assert len(first.recoveries) < 8
    assert first.claims[1:] != second.claims[1:]


def test_arrival_without_notification_is_picked_up_and_completion_drains_promptly(settings):
    async def scenario():
        gateway = QueueGateway([])
        orchestrator = BoundedOrchestrator(expected_jobs=3)
        configured = settings.model_copy(update={
            'swiftpress_afa_poll_interval_seconds':0.01,
            'swiftpress_afa_idle_max_seconds':0.05,
        })
        worker = module.DurableAnalysisWorker(gateway,orchestrator,configured)
        await worker.start()
        await asyncio.sleep(0.15)  # Already at maximum idle backoff.
        arrived = module.time.monotonic()
        gateway.jobs.extend([claim(1),claim(2),claim(3)])
        assert await asyncio.to_thread(orchestrator.drained.wait,0.5)
        elapsed = module.time.monotonic()-arrived
        await worker.stop()
        assert elapsed < 0.15  # Includes all three 5ms document operations.
        assert len(set(gateway.claimed)) == 3
    asyncio.run(scenario())
