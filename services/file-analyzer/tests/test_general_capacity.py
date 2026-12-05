"""Bounded, opt-in real-processor capacity tests; no hosted dependencies.

Fixtures use real native-text PDF pages plus an uncompressed XML metadata stream
for exact source byte sizes. They test those fixtures, not every possible 50 MB
raster/DOCX document and not Azure's 1-vCPU/2-GiB container limit.
"""
from __future__ import annotations
import asyncio
import ctypes
import hashlib
import importlib.util
import json
import multiprocessing as mp
import os
import sys
import time
import tempfile
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID
import fitz
import pytest
from app.canonical_artifact import resolve_canonical_artifact
from app.models import CanonicalArtifactContext, CoverageTier
from app.orchestrator import AnalysisOrchestrator
from app.settings import Settings
from app.worker import DurableAnalysisWorker
from dispatch_fakes import MemoryBus
from test_worker import QueueGateway, claim


def sized_pdf(size: int, pages: int) -> bytes:
    with fitz.open() as document:
        for number in range(pages):
            page=document.new_page(width=300,height=400)
            for line in range(6):
                page.insert_text((20,35+line*16),f"SwiftPress native text {number+1} line {line+1}",fontsize=10)
            page.draw_rect(fitz.Rect(20,180,80,220),color=(.8,.1,.1),fill=(.8,.1,.1))
        padding=max(0,size-len(document.tobytes())-300)
        for _ in range(6):
            document.set_xml_metadata('<fixture>'+('x'*padding)+'</fixture>')
            data=document.tobytes(deflate=False)
            delta=size-len(data)
            if delta==0:return data
            padding+=delta
            assert padding>=0
    raise AssertionError('failed to construct exact-sized valid PDF fixture')


def validator_for_fixture():
    # Import unchanged validator under a separate package name: both services
    # have an app package, and must not shadow each other in the test process.
    folder=Path(__file__).resolve().parents[2]/'file-validator'/'app'
    name='swiftpress_validator_capacity_fixture'
    if name not in sys.modules:
        spec=importlib.util.spec_from_file_location(name,folder/'__init__.py',submodule_search_locations=[str(folder)])
        module=importlib.util.module_from_spec(spec)
        sys.modules[name]=module
        spec.loader.exec_module(module)
    module=importlib.import_module(name+'.validator')
    models=importlib.import_module(name+'.models')
    return module,models


def peak_memory_bytes():
    if os.name=='nt':
        from ctypes import wintypes
        class Counters(ctypes.Structure):
            _fields_=[('cb',wintypes.DWORD),('faults',wintypes.DWORD)]+[(key,ctypes.c_size_t) for key in
                ('peak_working','working','peak_paged','paged','peak_nonpaged','nonpaged','pagefile','peak_pagefile')]
        counters=Counters();counters.cb=ctypes.sizeof(counters)
        kernel=ctypes.WinDLL('kernel32',use_last_error=True)
        kernel.GetCurrentProcess.restype=wintypes.HANDLE
        psapi=ctypes.WinDLL('psapi',use_last_error=True)
        psapi.GetProcessMemoryInfo.argtypes=[wintypes.HANDLE,ctypes.c_void_p,wintypes.DWORD]
        assert psapi.GetProcessMemoryInfo(kernel.GetCurrentProcess(),ctypes.byref(counters),counters.cb)
        return counters.peak_working
    import resource
    amount=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return amount if sys.platform=='darwin' else amount*1024


def tiers_for(service):
    specs=([('bw_blank',None,None,'blank_content'),('bw_minimum',0,25,'percentage_range'),
        ('bw_quarter',25.01,50,'percentage_range'),('bw_half',50.01,75,'percentage_range'),
        ('bw_whole',75.01,100,'percentage_range')] if service=='bw_print' else
        [('colored_blank',None,None,'blank_content'),('colored_minimum',.01,17.29,'percentage_range'),
         ('colored_quarter',17.30,26.73,'percentage_range'),('colored_medium',26.74,40.97,'percentage_range'),
         ('colored_whole',40.98,100,'percentage_range')])
    return [CoverageTier(coverage_tier_id=UUID(int=n+1),tier_code=code,display_name=code,
        trigger_type=trigger,minimum_coverage_pct=low,maximum_coverage_pct=high)
        for n,(code,low,high,trigger) in enumerate(specs)]


def general_process(number,service,size,pages,gate,ready,results,source_path=None):
    settings=Settings()
    original=Path(source_path).read_bytes() if source_path else sized_pdf(size,pages)
    assert len(original)==size
    canonical=CanonicalArtifactContext(file_id=UUID(int=number+1001),extension='pdf',canonical_bucket='order-files',
        canonical_object_path='local-capacity/fixture.pdf',canonical_mime_type='application/pdf',
        canonical_sha256_hex=hashlib.sha256(original).hexdigest(),canonical_page_count=pages)
    context=claim(number).model_copy(update={'service_code':service,'page_count':pages,
        'coverage_tiers':None if service=='book_binding' else tiers_for(service)})
    class Gateway(QueueGateway):
        cancellation_reads=0
        processor_start=None
        cpu_start=None
        def is_cancellation_requested(self,aid):
            self.cancellation_reads+=1
            if self.cancellation_reads==3:
                # This checkpoint is called from inside the original processor.
                # All five original process() calls must be live before release.
                ready.put({'pid':os.getpid(),'analysis':str(aid),'submission':str(context.submission_id),
                    'owner':self.owners[aid],'sourceBytes':size,'pages':pages,'service':service})
                assert gate.wait(35)
                self.processor_start=time.monotonic();self.cpu_start=time.process_time()
            return False
        def download_analysis_artifact(self,c):return resolve_canonical_artifact(canonical,original)
        def complete_analysis(self,aid,owner,result):
            assert self.owners[aid]==owner and result.total_pages==pages
            if service!='book_binding':assert len(result.page_results)==pages
            results.put({'pid':os.getpid(),'analysis':str(aid),'service':service,'sourceBytes':size,'pages':pages,
                'cpuSeconds':round(time.process_time()-self.cpu_start,4),
                'engineWallSeconds':round(time.monotonic()-self.processor_start,4),
                'peakWorkingSetBytes':peak_memory_bytes(),'claimCalls':self.claim_calls,
                'cancellationReads':self.cancellation_reads,'resultPages':result.total_pages})
            return aid
    async def scenario():
        gateway=Gateway([context]);bus=MemoryBus([context])
        worker=DurableAnalysisWorker(gateway,AnalysisOrchestrator(gateway,settings),settings,
            worker_id=f'general-capacity-{number}',workload_class='general',transport=bus)
        try:
            async with bus.receiver('general') as receiver:
                await worker._handle_message(receiver,await receiver.receive())
            assert len(bus.completed)==1
        finally:await worker.stop()
    asyncio.run(scenario())


@pytest.mark.parametrize('service',['bw_print','colored_print','book_binding'])
def test_real_50000000_byte_pdf_passes_unchanged_validator_and_canonical_resolver(service):
    module,models=validator_for_fixture()
    data=sized_pdf(50_000_000,11)
    context=models.ValidationContext(file_id=UUID(int=1),submission_id=UUID(int=2),service_code=service,
        original_file_name='capacity.pdf',mime_type='application/pdf',extension='pdf',size_bytes=len(data),
        original_bucket='order-files',original_object_path='local-capacity/fixture.pdf',
        validation_status=models.ValidationStatus.PENDING,validation_message=None,sha256_hex=None,page_count=None,
        preview_bucket=None,preview_object_path=None,preview_generated_at=None,maximum_file_size_bytes=104_857_600,
        allowed_extensions=['pdf','docx'],allowed_mime_types=['application/pdf',
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document'])
    inspected=module.FileValidator(None,SimpleNamespace(libreoffice_binary="not-used-for-pdf",exclusive_draft_writer_enabled=False))._inspect_original(context,data)
    assert inspected.status==models.ValidationStatus.VALID and inspected.page_count==11
    artifact=resolve_canonical_artifact(CanonicalArtifactContext(file_id=UUID(int=1),extension='pdf',
        canonical_bucket='order-files',canonical_object_path='local-capacity/fixture.pdf',
        canonical_mime_type='application/pdf',canonical_sha256_hex=inspected.canonical_sha256_hex,
        canonical_page_count=11),data)
    assert len(artifact.content)==50_000_000


def test_source_ceiling_is_not_invented_as_canonical_pdf_size_limit():
    data=sized_pdf(50_000_001,1)
    context=CanonicalArtifactContext(file_id=UUID(int=1),extension='docx',canonical_bucket='order-files',
        canonical_object_path='local-capacity/generated.pdf',canonical_mime_type='application/pdf',
        canonical_sha256_hex=hashlib.sha256(data).hexdigest(),canonical_page_count=1)
    assert len(resolve_canonical_artifact(context,data).content)==50_000_001


SCENARIOS={
 'five-light':[('book_binding',12000,1)]*5,
 'five-heavy-binding':[('book_binding',12_000_000,11)]*5,
 'five-heavy-bw':[('bw_print',50_000_000,11)]*5,
 'five-heavy-colored':[('colored_print',50_000_000,11)]*5,
 'mixed':[('bw_print',12000,1),('colored_print',12_000_000,11),('book_binding',50_000_000,11),
          ('bw_print',12_000_000,11),('colored_print',12000,1)],
 'five-exact-50MB':[('book_binding',50_000_000,11)]*5,
}

@pytest.mark.skipif(os.environ.get('AFA_HEAVY_TESTS')!='1',reason='explicit bounded five-process capacity run required')
@pytest.mark.parametrize('scenario',list(SCENARIOS))
def test_five_general_processes_with_real_processors(scenario):
    ctx=mp.get_context('spawn');gate=ctx.Event();ready=ctx.Queue();results=ctx.Queue()
    # Input manufacture is test setup, not an Analyzer workload. Construct each
    # exact-sized source once before starting the unchanged 35s worker-entry
    # budget. Every worker still independently reads, hashes and processes the
    # complete real bytes; no processor, claim or 90s completion check is mocked.
    fixture_folder=tempfile.TemporaryDirectory(prefix='swiftpress-capacity-')
    sources={}
    for _,size,pages in SCENARIOS[scenario]:
        key=(size,pages)
        if key not in sources:
            source=Path(fixture_folder.name)/f'{size}-{pages}.pdf'
            source.write_bytes(sized_pdf(size,pages));sources[key]=str(source)
    processes=[ctx.Process(target=general_process,args=(n,*spec,gate,ready,results,sources[(spec[1],spec[2])])) for n,spec in enumerate(SCENARIOS[scenario])]
    entry_started=time.monotonic()
    try:
        for process in processes:process.start()
        entries=[ready.get(timeout=35) for _ in range(5)]
        for key in ('pid','analysis','submission','owner'):assert len({e[key] for e in entries})==5
        assert results.empty(),'all five original processors must enter before any completes'
        entry_seconds=time.monotonic()-entry_started
        gate.set()
        completed=[results.get(timeout=90) for _ in range(5)]
        assert all(row['claimCalls']==1 for row in completed)
        assert {r['pid'] for r in completed}=={e['pid'] for e in entries}
        for process in processes:process.join(10);assert process.exitcode==0
        evidence={'scenario':scenario,'entries':entries,'completed':completed,'workerEntrySeconds':entry_seconds,'fixtureManufactureExcludedFromWorkerEntry':True,
            'peakWorkingSetSumBytes':sum(r['peakWorkingSetBytes'] for r in completed),
            'azureResourceLimitsEnforced':False,'brokerAndDatabase':'instrumented local doubles'}
        folder=Path(__file__).resolve().parents[3]/'node_modules'/'afa-capacity-evidence'
        folder.mkdir(exist_ok=True)
        (folder/(scenario+'.json')).write_text(json.dumps(evidence,indent=2),encoding='utf-8')
        print(json.dumps(evidence))
    finally:
        gate.set()
        for process in processes:
            if process.is_alive():process.terminate()
            process.join(5)
        fixture_folder.cleanup()
