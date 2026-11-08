"""Event-driven sibling progression; real original Book Binding execution.

Database/broker models are explicit doubles. Separate opt-in PostgreSQL tests
exercise the real SQL eligibility, locks and simultaneous continuation calls.
"""
from __future__ import annotations
import asyncio
import os
import threading
import time
from collections import Counter
from uuid import UUID
import fitz
import pytest
from app.dispatch import AnalysisDispatcher, DispatchEvent, DispatchState
from app.models import AnalysisArtifact, ReleaseResult
from app.orchestrator import AnalysisOrchestrator
from app.supabase_gateway import GatewayUnavailable
from app.worker import DurableAnalysisWorker
from dispatch_fakes import MemoryBus
from test_worker import claim

class SubmissionGateway:
    def __init__(self, sizes):
        self.lock=threading.RLock()
        self.contexts={};self.status={};self.requested=set();self.owners={};self.completed=Counter()
        self.claim_calls=0;self.continuation_calls=0;self.max_active=0;self.max_per_submission=Counter()
        self.gate=None;self.entered=threading.Event();self.checkpoints=Counter();self.hold_ids=set()
        with fitz.open() as document:
            document.new_page();self.pdf=document.tobytes()
        n=0
        for group,size in enumerate(sizes):
            for _ in range(size):
                c=claim(n).model_copy(update={'submission_id':UUID(int=5000+group),'service_code':'book_binding'})
                self.contexts[c.analysis_id]=c;self.status[c.analysis_id]='queued';n+=1
    def event(self,aid):return DispatchEvent(analysis_id=aid,event_id=UUID(int=aid.int+90000),lane='general')
    def head(self,sid):
        group=[aid for aid,c in self.contexts.items() if c.submission_id==sid]
        if any(self.status[aid] in {'processing','failed'} for aid in group):return None
        return next((aid for aid in group if aid in self.requested and self.status[aid]=='queued'),None)
    def state(self,aid,ready):
        return DispatchState(analysis_id=aid,file_id=self.contexts[aid].file_id,state='queued',
            event_id=self.event(aid).event_id,lanes=['general'] if ready else [])
    def prepare_dispatch(self,fid,settings):
        with self.lock:
            aid=next(aid for aid,c in self.contexts.items() if c.file_id==fid)
            self.requested.add(aid)
            return self.state(aid,self.head(self.contexts[aid].submission_id)==aid)
    def claim_event(self,event,wid,settings):
        with self.lock:
            self.claim_calls+=1;aid=event.analysis_id;c=self.contexts[aid]
            if aid not in self.requested or self.event(aid).event_id!=event.event_id:return 'invalid',None
            if self.status[aid] in {'completed','failed'}:return 'settled',None
            if self.head(c.submission_id)!=aid:return 'parked',None
            self.status[aid]='processing';self.owners[aid]=wid
            counts=Counter(self.contexts[x].submission_id for x,status in self.status.items() if status=='processing')
            self.max_active=max(self.max_active,sum(counts.values()))
            for sid,n in counts.items():self.max_per_submission[sid]=max(self.max_per_submission[sid],n)
            return 'claimed',c.model_copy(update={'worker_id':wid})
    def continue_dispatch(self,event,settings):
        with self.lock:
            self.continuation_calls+=1;aid=event.analysis_id
            if self.status[aid] not in {'completed','released'}:return None
            if self.status[aid]=='released':self.status[aid]='queued'
            next_id=self.head(self.contexts[aid].submission_id)
            return None if next_id is None else self.state(next_id,True)
    def is_cancellation_requested(self,aid):
        self.checkpoints[aid]+=1
        if aid in self.hold_ids and self.checkpoints[aid]==3:
            self.entered.set()
            assert self.gate.wait(130)
        return False
    def renew_analysis_lease(self,*args):return True
    def download_analysis_artifact(self,context):return AnalysisArtifact(content=self.pdf,source='validated_original')
    def complete_analysis(self,aid,wid,result):
        with self.lock:
            assert self.status[aid]=='processing' and self.owners[aid]==wid
            assert result.total_pages==1
            self.status[aid]='completed';self.completed[aid]+=1
            return aid
    def release_analysis(self,aid,wid):
        with self.lock:
            assert self.owners[aid]==wid;self.status[aid]='released'
        return ReleaseResult(released=True,canceled_submission_id=None)
    def finalize_canceled_submission(self,*args):pass

async def wait_until(predicate,timeout=5):
    deadline=time.monotonic()+timeout
    while not predicate():
        assert time.monotonic()<deadline,'event-driven progression did not finish'
        await asyncio.sleep(.01)

async def run_groups(settings,sizes,*,hold_seconds=0):
    gateway=SubmissionGateway(sizes);bus=MemoryBus()
    dispatcher=AnalysisDispatcher(gateway,bus,settings)
    for c in gateway.contexts.values():assert dispatcher.request(c.file_id).status.value=='queued'
    # Original admission sends only one head per independent submission.
    assert len(bus.queues['general'])==len(sizes)
    gateway.gate=threading.Event()
    gateway.hold_ids={next(aid for aid,c in gateway.contexts.items() if c.submission_id==UUID(int=5000+n)) for n in range(len(sizes))}
    workers=[DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings),settings,worker_id=f'general-{n}',transport=bus) for n in range(5)]
    started=time.monotonic()
    try:
        await asyncio.gather(*(w.start() for w in workers))
        await wait_until(lambda:gateway.max_active==len(sizes))
        # Simulate outstanding old sibling/duplicate notifications. Each is
        # settled into durable waiting state; none is repeatedly abandoned.
        for aid in gateway.requested:bus.publish(gateway.event(aid))
        if len(sizes)<5:
            await wait_until(lambda:len(bus.completed)>=len(gateway.requested))
        # With all five workers occupied, remaining notifications stay safely
        # unreceived in the broker until capacity returns.
        before=gateway.claim_calls
        if hold_seconds:await asyncio.sleep(hold_seconds)
        else:await asyncio.sleep(.05)
        assert gateway.claim_calls==before,'idle broker receives must not query the database'
        assert not bus.abandoned and not bus.dead
        gateway.gate.set()
        await wait_until(lambda:sum(gateway.completed.values())==sum(sizes))
        assert set(gateway.completed.values())=={1}
        assert max(gateway.max_per_submission.values())==1
        assert gateway.max_active==len(sizes)
        assert not bus.abandoned and not bus.dead
        print({'groups':sizes,'maxConcurrent':gateway.max_active,'maxPerSubmission':1,
            'completed':sum(gateway.completed.values()),'abandoned':0,'deadLettered':0,
            'wallSeconds':round(time.monotonic()-started,3),'idleClaimCalls':0,'continuationCalls':gateway.continuation_calls})
    finally:
        gateway.gate.set();await asyncio.gather(*(w.stop() for w in workers))

@pytest.mark.parametrize('sizes',[[3],[1,1,1,1,1],[1,2,3,1,2]])
def test_original_processors_advance_submission_heads_without_abandonment(settings,sizes):
    asyncio.run(run_groups(settings,sizes))

@pytest.mark.skipif(os.environ.get('AFA_LONG_CONTINUATION_TESTS')!='1',reason='explicit bounded 105-second predecessor test opt-in')
def test_predecessor_longer_than_old_twenty_delivery_budget(settings):
    # Previous implementation could spend 20 deliveries * 5 seconds = 100s.
    # Hold the actual original processor for 105 real wall-clock seconds.
    asyncio.run(run_groups(settings,[3],hold_seconds=105))

def test_publish_failure_redelivers_completed_predecessor_without_reprocessing(settings):
    async def scenario():
        gateway=SubmissionGateway([2]);bus=MemoryBus();dispatcher=AnalysisDispatcher(gateway,bus,settings)
        for c in gateway.contexts.values():dispatcher.request(c.file_id)
        worker=DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings),settings,transport=bus)
        original_publish=bus.publish;attempts=0
        def interrupted(event):
            nonlocal attempts
            attempts+=1
            if attempts==1:raise GatewayUnavailable('ambiguous successor publication')
            original_publish(event)
        bus.publish=interrupted;worker._stop.set() # no five-second backoff in this focused fault test
        try:
            async with bus.receiver('general') as receiver:
                predecessor=await receiver.receive()
                await worker._handle_message(receiver,predecessor)
                assert len(bus.abandoned)==1 and sum(gateway.completed.values())==1
                await worker._handle_message(receiver,predecessor)
                successor=await receiver.receive()
                await worker._handle_message(receiver,successor)
                assert sum(gateway.completed.values())==2 and set(gateway.completed.values())=={1}
                assert attempts==2 and not bus.dead
        finally:await worker.stop()
    asyncio.run(scenario())

def test_lost_lock_after_completion_still_wakes_authoritative_successor(settings):
    async def scenario():
        gateway=SubmissionGateway([2]);bus=MemoryBus();bus.lock_failure=[]
        for c in gateway.contexts.values():AnalysisDispatcher(gateway,bus,settings).request(c.file_id)
        class LockLoss(AnalysisOrchestrator):
            def execute_claimed(self,*args):
                result=super().execute_claimed(*args)
                # Model a renewal callback observed after authoritative completion.
                asyncio.run(bus.lock_failure[-1](None,RuntimeError('lock lost')))
                return result
        worker=DurableAnalysisWorker(gateway,LockLoss(gateway,settings),settings,transport=bus)
        try:
            async with bus.receiver('general') as receiver:
                await worker._handle_message(receiver,await receiver.receive())
                assert sum(gateway.completed.values())==1 and len(bus.queues['general'])==1
                assert not bus.completed and not bus.abandoned
        finally:await worker.stop()
    asyncio.run(scenario())


def test_shutdown_release_publishes_same_eligible_head_before_settling_old_message(settings):
    async def scenario():
        gateway=SubmissionGateway([2]);bus=MemoryBus();gateway.gate=threading.Event();gateway.hold_ids={UUID(int=1)}
        for c in gateway.contexts.values():AnalysisDispatcher(gateway,bus,settings).request(c.file_id)
        worker=DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings),settings,transport=bus)
        await worker.start();await wait_until(gateway.entered.is_set)
        stopping=asyncio.create_task(worker.stop());await asyncio.sleep(.01);gateway.gate.set();await stopping
        assert not gateway.completed and gateway.status[UUID(int=1)]=='queued'
        assert len(bus.completed)==1 and not bus.abandoned
        assert len(bus.queues['general'])==1
        assert DispatchEvent.model_validate_json(bus.queues['general'][0]).analysis_id==UUID(int=1)
    asyncio.run(scenario())
