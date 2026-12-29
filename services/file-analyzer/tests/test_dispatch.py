from __future__ import annotations
import asyncio
import multiprocessing as mp
import os
import threading
import time
from types import SimpleNamespace
from uuid import UUID
import pytest
import fitz
from app.dispatch import AnalysisDispatcher, DispatchEvent, DispatchState
from app.models import AnalysisArtifact, AnalyzeOutcome, AnalyzeResponse
from app.orchestrator import AnalysisOrchestrator
from app.settings import Settings
from app.supabase_gateway import AnalysisNotEligible, GatewayUnavailable
from app.worker import DurableAnalysisWorker
from dispatch_fakes import MemoryBus
from test_worker import claim, QueueGateway, BoundedOrchestrator
from test_gateway import gateway as make_gateway

FILE = UUID(int=1001)
AID = UUID(int=1)
EID = UUID(int=90001)

class RequestGateway:
    def __init__(self, state="queued", error=None):
        self.calls = 0
        self.state, self.error = state, error
    def prepare_dispatch(self, file_id, settings):
        self.calls += 1
        if self.error: raise self.error
        return DispatchState(file_id=file_id,analysis_id=AID,state=self.state,
            event_id=EID if self.state=="queued" else None,
            lanes=["general"] if self.state=="queued" else [])

@pytest.mark.parametrize("state", ["processing","completed","failed"])
def test_owned_and_terminal_requests_never_redispatch(settings,state):
    gateway, bus = RequestGateway(state), MemoryBus()
    result = AnalysisDispatcher(gateway,bus,settings).request(FILE)
    assert result.status.value == {"processing":"in_progress"}.get(state,state)
    assert not any(bus.queues.values())
    assert gateway.calls == 1

def test_immediate_dispatch_and_repeated_requests_reuse_exact_identity(settings):
    gateway, bus = RequestGateway(), MemoryBus()
    subject = AnalysisDispatcher(gateway,bus,settings)
    assert subject.request(FILE).status == AnalyzeOutcome.QUEUED
    assert subject.request(FILE).analysis_id == AID
    events = [DispatchEvent.model_validate_json(message) for q in bus.queues.values() for message in q]
    assert len(events)==2
    assert {e.analysis_id for e in events}=={AID}
    assert {e.event_id for e in events}=={EID}
    assert all(set(e.model_dump())=={"version","analysis_id","event_id","lane"} for e in events)

@pytest.mark.parametrize("error", [AnalysisNotEligible("denied"),GatewayUnavailable("timeout")])
def test_ineligible_or_ambiguous_registration_never_publishes_or_blindly_replays(settings,error):
    gateway, bus = RequestGateway(error=error), MemoryBus()
    result = AnalysisDispatcher(gateway,bus,settings).request(FILE)
    assert result.status in {AnalyzeOutcome.UNSUPPORTED,AnalyzeOutcome.RETRYABLE}
    assert gateway.calls==1 and not any(bus.queues.values())

def test_partial_or_ambiguous_publish_is_never_reported_as_queued(settings):
    class Publisher:
        calls=0
        def publish(self,event):
            self.calls+=1
            if self.calls==1: raise GatewayUnavailable("lost publication response")
    bus=Publisher()
    result=AnalysisDispatcher(RequestGateway(),bus,settings).request(FILE)
    assert result.status==AnalyzeOutcome.RETRYABLE and result.retryable and bus.calls==1

@pytest.mark.parametrize("data", [None,{}, {"state":"queued"}, {"analysis_id":str(AID),"file_id":str(FILE),"state":"processing","event_id":str(EID),"lanes":[]}])
def test_malformed_present_dispatch_state_fails_closed(settings,data):
    gateway,client=make_gateway(settings)
    client.responses["prepare_file_analysis_dispatch"]=data
    with pytest.raises(GatewayUnavailable): gateway.prepare_dispatch(FILE,settings)
    assert len(client.calls)==1

def test_duplicate_delivery_executes_only_one_owned_attempt(settings):
    async def scenario():
        gateway,orch,bus=QueueGateway([claim(0)]),BoundedOrchestrator(),MemoryBus()
        worker=DurableAnalysisWorker(gateway,orch,settings,worker_id="duplicate-owner",transport=bus)
        event=DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json()
        try:
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver,event)
                await worker._handle_message(receiver,event)
            assert len(orch.processed)==1 and len(bus.completed)==2
            assert gateway.owners[AID]=="duplicate-owner"
        finally: await worker.stop()
    asyncio.run(scenario())

@pytest.mark.parametrize("body", ["{}", "not json", "x"*1025,
    '{"version":1,"analysis_id":"00000000-0000-0000-0000-000000000001","event_id":"00000000-0000-0000-0000-000000090001","lane":"interactive"}'])
def test_malformed_or_wrong_lane_message_never_reaches_database(settings,body):
    async def scenario():
        gateway,bus=QueueGateway([claim(0)]),MemoryBus()
        worker=DurableAnalysisWorker(gateway,BoundedOrchestrator(),settings,transport=bus)
        try:
            async with bus.receiver("general") as receiver: await worker._handle_message(receiver,body)
            assert gateway.claim_calls==0 and len(bus.dead)==1
        finally: await worker.stop()
    asyncio.run(scenario())

def test_idle_ten_thousand_receives_make_zero_database_requests(settings):
    async def scenario():
        gateway=QueueGateway([])
        recovery=[]
        gateway.recover_stale_analyses=lambda *_: recovery.append(True)
        worker=DurableAnalysisWorker(gateway,BoundedOrchestrator(),settings)
        from contextlib import asynccontextmanager
        class IdleTransport:
            count=0
            @asynccontextmanager
            async def receiver(self,lane): yield self
            async def receive(self):
                self.count+=1
                if self.count==10000: worker._stop.set()
                return None
        bus=IdleTransport();worker._transport=bus
        await worker.start();await worker._scheduler;await worker.stop()
        assert bus.count==10000 and gateway.claim_calls==0 and recovery==[]
    asyncio.run(scenario())

@pytest.mark.parametrize("outcome",[AnalyzeOutcome.RETRYABLE,AnalyzeOutcome.COMPLETED,AnalyzeOutcome.FAILED,AnalyzeOutcome.CANCELED])
def test_settlement_requires_confirmed_terminal_result(settings,outcome):
    class Orchestrator:
        def execute_claimed(self,context,should_stop):
            return AnalyzeResponse(file_id=context.file_id,analysis_id=context.analysis_id,status=outcome)
    async def scenario():
        gateway,bus=QueueGateway([claim(0)]),MemoryBus()
        worker=DurableAnalysisWorker(gateway,Orchestrator(),settings,transport=bus)
        try:
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver,DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json())
            assert len(bus.completed)==int(outcome!=AnalyzeOutcome.RETRYABLE)
            assert len(bus.abandoned)==int(outcome==AnalyzeOutcome.RETRYABLE)
        finally: await worker.stop()
    asyncio.run(scenario())

def test_message_lock_loss_stops_processing_without_settling_lost_delivery(settings):
    from app.orchestrator import WorkerStopping
    async def scenario():
        bus=MemoryBus();bus.lock_failure=[]
        gateway=QueueGateway([claim(0)])
        started=threading.Event()
        class Orchestrator:
            def execute_claimed(self,context,should_stop):
                started.set()
                end=time.monotonic()+2
                while not should_stop():
                    assert time.monotonic()<end
                    time.sleep(.005)
                raise WorkerStopping()
        worker=DurableAnalysisWorker(gateway,Orchestrator(),settings,transport=bus)
        try:
            async with bus.receiver("general") as receiver:
                task=asyncio.create_task(worker._handle_message(receiver,DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json()))
                assert await asyncio.to_thread(started.wait,1)
                await bus.lock_failure[0](None,None)
                await task
            assert not bus.completed and not bus.abandoned
        finally: await worker.stop()
    asyncio.run(scenario())

# Five independently spawned Python interpreters run the original Book Binding
# processor and AnalysisOrchestrator. A barrier at artifact admission proves all
# five own distinct submissions before any is allowed to complete. Messaging
# and database boundaries are instrumented local fakes, not hosted services.
def _process_worker(number,gate,ready,results):
    settings=Settings()
    context=claim(number).model_copy(update={"service_code":"book_binding"})
    document=fitz.open();document.new_page();pdf=document.tobytes();document.close()
    class Gateway(QueueGateway):
        def is_cancellation_requested(self,aid): return False
        def download_analysis_artifact(self,c):
            ready.put((os.getpid(),str(c.analysis_id),str(c.submission_id),c.worker_id,time.monotonic()))
            assert gate.wait(20)
            return AnalysisArtifact(content=pdf,source="validated_original")
        def complete_analysis(self,aid,wid,result):
            assert self.owners[aid]==wid
            assert result.summary=={"processor":"book_binding","result":"canonical_pdf_page_count"}
            results.put((os.getpid(),str(aid),result.total_pages,self.claim_calls))
            return aid
    async def scenario():
        gateway=Gateway([context]);bus=MemoryBus([context])
        worker=DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings),settings,
            worker_id=f"replica-{number}",transport=bus)
        try:
            async with bus.receiver("general") as receiver:
                message=await receiver.receive()
                await worker._handle_message(receiver,message)
            assert len(bus.completed)==1
        finally: await worker.stop()
    asyncio.run(scenario())

def test_five_independent_processes_run_original_engine_concurrently():
    ctx=mp.get_context("spawn")
    gate,ready,results=ctx.Event(),ctx.Queue(),ctx.Queue()
    processes=[ctx.Process(target=_process_worker,args=(n,gate,ready,results)) for n in range(5)]
    try:
        for process in processes: process.start()
        entries=[ready.get(timeout=35) for _ in range(5)]
        assert len({entry[0] for entry in entries})==5
        assert len({entry[1] for entry in entries})==5
        assert len({entry[2] for entry in entries})==5
        assert len({entry[3] for entry in entries})==5
        assert results.empty(), "none may finish before all five have entered processing"
        gate.set()
        completed=[results.get(timeout=20) for _ in range(5)]
        assert all(row[2]==1 and row[3]==1 for row in completed)
        for process in processes:
            process.join(10)
            assert process.exitcode==0
        print("five-process evidence:",entries,"completion:",completed)
    finally:
        gate.set()
        for process in processes:
            if process.is_alive(): process.terminate()
            process.join(5)


def test_sixth_notification_waits_for_five_busy_consumers(settings):
    async def scenario():
        gateway,bus=QueueGateway([claim(n) for n in range(6)]),MemoryBus([claim(n) for n in range(6)])
        gate,entered=threading.Event(),threading.Event()
        class Orchestrator(BoundedOrchestrator):
            def execute_claimed(self,context,should_stop):
                with self.lock:
                    self.active+=1
                    self.maximum_active=max(self.maximum_active,self.active)
                    if self.active==5: entered.set()
                assert gate.wait(5)
                with self.lock:
                    self.active-=1
                    self.processed.append(context.analysis_id)
                    if len(self.processed)==6:self.drained.set()
                return AnalyzeResponse(file_id=context.file_id,analysis_id=context.analysis_id,status=AnalyzeOutcome.COMPLETED)
        orch=Orchestrator()
        workers=[DurableAnalysisWorker(gateway,orch,settings,worker_id=f"consumer-{n}",transport=bus) for n in range(5)]
        try:
            for worker in workers:await worker.start()
            assert await asyncio.to_thread(entered.wait,2)
            assert len(gateway.claimed)==5 and len(bus.queues['general'])==1
            gate.set()
            assert await asyncio.to_thread(orch.drained.wait,2)
            assert orch.maximum_active==5 and len(set(orch.processed))==6
        finally:
            gate.set()
            await asyncio.gather(*(worker.stop() for worker in workers))
    asyncio.run(scenario())


def test_request_to_processing_latency_and_bounded_calls(settings):
    async def scenario():
        gateway,bus=QueueGateway([claim(0)]),MemoryBus()
        entered=threading.Event(); latency=[]
        class Orchestrator:
            def execute_claimed(self,context,should_stop):
                latency.append(time.monotonic()-requested[0]);entered.set()
                return AnalyzeResponse(file_id=context.file_id,analysis_id=context.analysis_id,status=AnalyzeOutcome.COMPLETED)
        worker=DurableAnalysisWorker(gateway,Orchestrator(),settings,transport=bus)
        admission=RequestGateway()
        try:
            await worker.start()
            requested=[time.monotonic()]
            response=AnalysisDispatcher(admission,bus,settings).request(FILE)
            assert response.status==AnalyzeOutcome.QUEUED
            assert await asyncio.to_thread(entered.wait,1)
            await worker.stop()
            assert admission.calls==1 and gateway.claim_calls==1
            assert latency[0]<0.5
            print("local fake-broker dispatch-to-execution seconds:",latency[0],"admission/claim calls:",admission.calls,gateway.claim_calls)
        finally:
            if worker._scheduler is not None: await worker.stop()
    asyncio.run(scenario())


@pytest.mark.parametrize("reconciled",[True,False])
def test_lost_completion_response_reconciles_without_reexecuting(settings,reconciled):
    from app.models import AnalysisLifecycleStatus,ProcessorResult
    class Gateway(QueueGateway):
        completions=0
        reads=0
        def is_cancellation_requested(self,aid): return False
        def complete_analysis(self,*args):
            self.completions+=1
            raise GatewayUnavailable("ambiguous completion")
        def get_analysis_state(self,aid):
            self.reads+=1
            if not reconciled: raise GatewayUnavailable("database unavailable")
            return SimpleNamespace(analysis_id=AID,file_id=FILE,status=AnalysisLifecycleStatus.COMPLETED)
    class Processor:
        requires_artifact=False
        calls=0
        def process(self,context,artifact=None,cancellation_checkpoint=None):
            self.calls+=1
            return ProcessorResult(total_pages=1,summary={},page_results=[])
    async def scenario():
        gateway,bus,processor=Gateway([claim(0)]),MemoryBus(),Processor()
        worker=DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings,{"bw_print":processor}),settings,transport=bus)
        try:
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver,DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json())
            assert gateway.completions==1 and gateway.reads==1 and processor.calls==1
            assert len(bus.completed)==int(reconciled)
            assert len(bus.abandoned)==int(not reconciled)
        finally: await worker.stop()
    asyncio.run(scenario())

def test_connect_failure_backoff_is_bounded_and_preserves_ambiguous_claim_delay(settings, monkeypatch):
    from httpx import ConnectTimeout, ReadTimeout

    class Gateway(QueueGateway):
        def claim_event(self, *args):
            self.claim_calls += 1
            cause = ConnectTimeout if self.claim_calls <= 6 else ReadTimeout
            raise GatewayUnavailable("claim unavailable") from cause("timeout")

    async def scenario():
        gateway, bus = Gateway([claim(0)]), MemoryBus()
        worker = DurableAnalysisWorker(gateway, BoundedOrchestrator(), settings, transport=bus)
        delays = []

        async def wait(stop, timeout):
            stop.close()
            delays.append(timeout)
            raise TimeoutError

        monkeypatch.setattr(asyncio, "wait_for", wait)
        try:
            async with bus.receiver("general") as receiver:
                for _ in range(7):
                    await worker._handle_message(receiver, DispatchEvent(
                        analysis_id=AID, event_id=EID, lane="general").model_dump_json())
            assert delays == [0.5, 1, 2, 4, 5, 5, 5]
            assert len(bus.abandoned) == gateway.claim_calls == 7
            assert not bus.completed
        finally:
            await worker.stop()
    asyncio.run(scenario())


def test_claim_outage_abandons_once_without_fallback_or_database_recovery(settings):
    class Gateway(QueueGateway):
        def claim_event(self,*args):
            self.claim_calls+=1
            raise GatewayUnavailable("claim timed out")
        def recover_stale_analyses(self,*args): raise AssertionError("autonomous recovery forbidden")
    async def scenario():
        gateway,bus=Gateway([claim(0)]),MemoryBus()
        worker=DurableAnalysisWorker(gateway,BoundedOrchestrator(),settings,transport=bus)
        worker._stop.set()  # End backoff promptly; no scheduler is started.
        try:
            async with bus.receiver("general") as receiver:
                for _ in range(3):
                    await worker._handle_message(receiver,DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json())
            assert gateway.claim_calls==3 and len(bus.abandoned)==3 and not bus.completed
        finally: await worker.stop()
    asyncio.run(scenario())

def test_worker_crash_before_claim_allows_redelivery_to_another_worker(settings):
    async def scenario():
        gateway,orch,bus=QueueGateway([claim(0)]),BoundedOrchestrator(),MemoryBus([claim(0)])
        async with bus.receiver("general") as receiver:
            abandoned_by_crash=await receiver.receive()
            assert gateway.claim_calls==0
        # Broker redelivers the same Peek-Lock body after consumer loss.
        worker=DurableAnalysisWorker(gateway,orch,settings,worker_id="replacement",transport=bus)
        try:
            async with bus.receiver("general") as receiver:
                await worker._handle_message(receiver,abandoned_by_crash)
            assert gateway.claim_calls==1 and len(orch.processed)==1 and len(bus.completed)==1
        finally: await worker.stop()
    asyncio.run(scenario())

def test_graceful_shutdown_releases_active_attempt_and_abandons_delivery(settings):
    from app.orchestrator import WorkerStopping
    class Gateway(QueueGateway):
        releases=0
        def release_analysis(self,*args):
            self.releases+=1
            return super().release_analysis(*args)
    async def scenario():
        gateway,bus=Gateway([claim(0)]),MemoryBus([claim(0)])
        started=threading.Event()
        class Orchestrator:
            def execute_claimed(self,context,should_stop):
                started.set()
                deadline=time.monotonic()+3
                while not should_stop():
                    assert time.monotonic()<deadline
                    time.sleep(.005)
                raise WorkerStopping()
        worker=DurableAnalysisWorker(gateway,Orchestrator(),settings,transport=bus)
        await worker.start()
        assert await asyncio.to_thread(started.wait,1)
        await worker.stop()
        assert gateway.releases==1 and len(bus.abandoned)==1 and not bus.completed
    asyncio.run(scenario())

def test_lost_broker_settlement_response_never_reexecutes_completed_job(settings):
    async def scenario():
        gateway,orch,bus=QueueGateway([claim(0)]),BoundedOrchestrator(),MemoryBus()
        worker=DurableAnalysisWorker(gateway,orch,settings,transport=bus)
        event=DispatchEvent(analysis_id=AID,event_id=EID,lane="general").model_dump_json()
        try:
            async with bus.receiver("general") as receiver:
                async def lost(message):raise RuntimeError("settlement reply lost")
                receiver.complete=lost
                with pytest.raises(RuntimeError):await worker._handle_message(receiver,event)
            async with bus.receiver("general") as receiver:await worker._handle_message(receiver,event)
            assert len(orch.processed)==1 and len(bus.completed)==1
        finally:await worker.stop()
    asyncio.run(scenario())

def test_sdk_sender_uses_minimal_body_new_delivery_id_and_bounded_timeout(settings,monkeypatch):
    import azure.servicebus
    from pydantic import SecretStr
    from app.service_bus import ServiceBusTransport
    sent=[]
    class Sender:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def send_messages(self,message,**kwargs):sent.append((message,kwargs))
    class Client:
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def get_queue_sender(self,name):assert name=="afa-general";return Sender()
    monkeypatch.setattr(azure.servicebus.ServiceBusClient,'from_connection_string',lambda *args,**kwargs:Client())
    transport=ServiceBusTransport(settings.model_copy(update={"swiftpress_afa_bus_connection_string":SecretStr("local-test-only")}))
    event=DispatchEvent(analysis_id=AID,event_id=EID,lane="general")
    transport.publish(event);transport.publish(event)
    assert len(sent)==2 and sent[0][0].message_id!=sent[1][0].message_id
    assert DispatchEvent.model_validate_json(str(sent[0][0]))==event
    assert sent[0][1]=={"timeout":10}

def test_async_managed_identity_transport_dependency_is_available():
    from azure.identity.aio import ManagedIdentityCredential
    async def scenario():
        credential=ManagedIdentityCredential()
        await credential.close()
    asyncio.run(scenario())


def test_parked_request_has_durable_identity_but_publishes_no_sibling_notification(settings):
    class Parked(RequestGateway):
        def prepare_dispatch(self,file_id,settings):
            return DispatchState(file_id=file_id,analysis_id=AID,state='queued',event_id=EID,lanes=[])
    bus=MemoryBus();result=AnalysisDispatcher(Parked(),bus,settings).request(FILE)
    assert result.status is AnalyzeOutcome.QUEUED and result.analysis_id==AID
    assert not any(bus.queues.values())

@pytest.mark.parametrize('data',[{},[],{'analysis_id':str(AID),'file_id':str(FILE),'state':'queued','event_id':str(EID),'lanes':[]},
    {'analysis_id':str(AID),'file_id':str(FILE),'state':'completed','event_id':None,'lanes':[]}])
def test_continuation_rpc_malformed_or_ineligible_response_fails_closed(settings,data):
    gateway,client=make_gateway(settings)
    client.responses['continue_file_analysis_dispatch']=data
    with pytest.raises(GatewayUnavailable):gateway.continue_dispatch(DispatchEvent(analysis_id=AID,event_id=EID,lane='general'),settings)
    assert [name for name,_ in client.calls]==['continue_file_analysis_dispatch']


def test_known_parked_notification_is_settled_without_abandonment_or_processing(settings):
    class Gateway(QueueGateway):
        def claim_event(self,*args):return 'parked',None
        def continue_dispatch(self,*args):raise AssertionError('a blocked sibling is not a predecessor completion')
    async def scenario():
        bus=MemoryBus();gateway=Gateway([]);orchestrator=BoundedOrchestrator()
        worker=DurableAnalysisWorker(gateway,orchestrator,settings,transport=bus)
        try:
            async with bus.receiver('general') as receiver:
                await worker._handle_message(receiver,DispatchEvent(analysis_id=AID,event_id=EID,lane='general').model_dump_json())
            assert len(bus.completed)==1 and not bus.abandoned and not orchestrator.processed
        finally:await worker.stop()
    asyncio.run(scenario())
