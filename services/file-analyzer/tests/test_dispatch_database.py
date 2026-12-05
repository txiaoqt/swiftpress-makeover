"""Opt-in real PostgreSQL race tests, restricted to our disposable local clone."""
from __future__ import annotations
import concurrent.futures
import json
import os
import subprocess
import time
from pathlib import Path
from uuid import uuid4
import pytest

APPROVED_CONTAINERS={"supabase_db_swiftpress-seven-qa-20261029-1820", "swiftpress-reliability-regression-db-20261205"}
CONTAINER=os.environ.get("AFA_TEST_CONTAINER", "supabase_db_swiftpress-seven-qa-20261029-1820")

def verify_disposable_context():
    assert CONTAINER in APPROVED_CONTAINERS, "explicit disposable database required"
    if CONTAINER == "swiftpress-reliability-regression-db-20261205":
        result=subprocess.run(["docker","inspect",CONTAINER],capture_output=True,timeout=10)
        assert result.returncode==0
        metadata=json.loads(result.stdout)[0]
        assert metadata["Name"]=="/"+CONTAINER and metadata["State"]["Running"] is True
        assert metadata["Config"]["Labels"].get("swiftpress.task")=="reliability-correction"
        assert not any(metadata["NetworkSettings"].get("Ports",{}).values()), "no published database port"

SOURCE=os.environ.get("AFA_TEST_DATABASE", "")

@pytest.mark.skipif(os.environ.get("AFA_TEST_CONTAINER") not in APPROVED_CONTAINERS, reason="explicit isolated local database opt-in required")
def test_five_parallel_exact_claims_duplicate_race_and_owned_completion():
    verify_disposable_context()
    import re
    assert re.fullmatch(r"afa_(?:general|v2)_[0-9a-f]+", SOURCE), "explicit owned General test database required"
    target="afa_dispatch_concurrency_"+uuid4().hex[:10]
    def sql(text, database=target):
        result=subprocess.run(["docker","exec","-i",CONTAINER,"psql","-U","postgres","-d",database,
            "-X","-qAt","-v","ON_ERROR_STOP=1"],input=text.encode(),capture_output=True,timeout=30)
        assert result.returncode==0,result.stderr.decode()[-1500:]
        return result.stdout.decode().strip()
    sql(f"CREATE DATABASE {target} TEMPLATE {SOURCE};",database="postgres")
    repo=Path(__file__).resolve().parents[3]
    original=(repo/"supabase/tests/database/061_durable_analyzer_worker_queue.test.sql").read_text(encoding="utf-8")
    fixture=original[original.index('INSERT INTO public.branches'):original.index('CREATE TEMP TABLE worker_claims')]
    fixture=fixture.replace('610','274').replace('061','274')
    sql(fixture+"UPDATE public.order_submissions SET service_code='book_binding' WHERE id::text LIKE '%27410%'; UPDATE public.order_files SET page_count=11,size_bytes=50000000 WHERE id::text LIKE '%27420%';")
    def service(statement):
        return sql("BEGIN; SET LOCAL ROLE service_role; SET LOCAL request.jwt.claims='{\"role\":\"service_role\"}'; "+statement+"; COMMIT;")
    requests=[json.loads(service(f"SELECT public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-00000027420{n}','dispatch-load',3,10,10485760)")) for n in range(1,7)]
    def claim(pair):
        n,request=pair
        start=time.monotonic()
        data=json.loads(service(f"SELECT public.claim_file_analysis_event('{request['analysis_id']}','{request['event_id']}','parallel-{n}','dispatch-load','general',120,3)"))
        return data,time.monotonic()-start
    start=time.monotonic()
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        claims=list(pool.map(claim,enumerate(requests[:5])))
    assert all(data['state']=='claimed' for data,_ in claims)
    assert len({data['claim']['worker_id'] for data,_ in claims})==5
    assert len({data['claim']['submission_id'] for data,_ in claims})==5
    elapsed=time.monotonic()-start
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        raced=list(pool.map(claim,[(n+10,requests[5]) for n in range(10)]))
    assert sum(data['state']=='claimed' for data,_ in raced)==1
    assert all(data['state'] in {'claimed','busy','parked'} for data,_ in raced)
    all_claims=[data['claim'] for data,_ in claims]+[data['claim'] for data,_ in raced if data['state']=='claimed']
    for context in all_claims:
        # Original Book Binding completion contract, no new result format.
        summary=json.dumps({'processor':'book_binding','result':'canonical_pdf_page_count'})
        completed=service(f"SELECT public.complete_registered_customer_file_analysis_attempt('{context['analysis_id']}','{context['worker_id']}',11,'{summary}'::jsonb,'[]'::jsonb)")
        assert completed==context['analysis_id']
    assert sql("SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.id::text LIKE '%27420%' AND a.status='completed'")=='6'
    print({'database':target,'fiveClaimSeconds':elapsed,'individualClaimSeconds':[round(t,4) for _,t in claims],
        'parallelClaimRpcCalls':5,'duplicateRaceRpcCalls':10,'duplicateWinners':1,'completed':6,'queryFailures':0,'timeouts':0})


@pytest.mark.skipif(os.environ.get("AFA_TEST_CONTAINER") not in APPROVED_CONTAINERS, reason="explicit isolated local database opt-in required")
def test_authorized_http_source_boundary_uses_real_dispatch_transaction(settings):
    """Actual API/gateway/SQL chain; broker publication is captured, not hosted."""
    verify_disposable_context()
    import re
    from types import SimpleNamespace
    from uuid import UUID
    from fastapi.testclient import TestClient
    from app.main import create_app
    from app.supabase_gateway import SupabaseGateway
    assert re.fullmatch(r"afa_(?:general|v2)_[0-9a-f]+", SOURCE)
    target="afa_dispatch_boundary_"+uuid4().hex[:10]
    def sql(statement, database=target, allow_error=False):
        result=subprocess.run(["docker","exec","-i",CONTAINER,"psql","-U","postgres","-d",database,
            "-X","-qAt","-v","ON_ERROR_STOP=1","-v","VERBOSITY=verbose"],
            input=statement.encode(),capture_output=True,timeout=30)
        if result.returncode:
            message=result.stderr.decode()
            if allow_error:
                error=RuntimeError("local SQL rejected request")
                match=re.search(r"ERROR:\s+([A-Z0-9]{5}):",message)
                error.code=match.group(1) if match else "unknown"
                raise error
            raise AssertionError(message[-1200:])
        return result.stdout.decode().strip()
    sql(f"CREATE DATABASE {target} TEMPLATE {SOURCE};",database="postgres")
    original=(Path(__file__).resolve().parents[3]/"supabase/tests/database/061_durable_analyzer_worker_queue.test.sql").read_text(encoding="utf-8")
    fixture=original[original.index('INSERT INTO public.branches'):original.index('CREATE TEMP TABLE worker_claims')]
    sql(fixture.replace('610','775').replace('061','775'))
    class Client:
        def rpc(self,name,parameters):
            assert name=='prepare_file_analysis_dispatch'
            def execute():
                values=','.join(key+'=>'+(str(value) if isinstance(value,int) else "'"+str(value).replace("'","''")+"'") for key,value in parameters.items())
                body=sql("BEGIN; SET LOCAL ROLE service_role; SET LOCAL request.jwt.claims='{\"role\":\"service_role\"}'; SELECT public."+name+"("+values+"); COMMIT;",allow_error=True)
                return SimpleNamespace(data=json.loads(body))
            return SimpleNamespace(execute=execute)
    class Publisher:
        def __init__(self):self.events=[]
        def publish(self,event):self.events.append(event)
    publisher=Publisher()
    api=TestClient(create_app(settings,SupabaseGateway(settings,Client()),publisher=publisher))
    headers={'Authorization':'Bearer '+settings.swiftpress_afa_shared_secret.get_secret_value()}
    for n,size in enumerate((49_999_999,50_000_000,50_000_001),1):
        file_id=f'00000000-0000-0000-0000-00000077520{n}'
        sql(f"UPDATE public.order_files SET size_bytes={size},page_count=11 WHERE id='{file_id}';")
        before=len(publisher.events)
        unauthorized=api.post('/v1/analyze',json={'file_id':file_id})
        assert unauthorized.status_code==401 and len(publisher.events)==before
        responses=[api.post('/v1/analyze',json={'file_id':file_id},headers=headers) for _ in range(3 if size>50_000_000 else 1)]
        if size<=50_000_000:
            assert responses[0].status_code==202 and responses[0].json()['status']=='queued'
            assert len(publisher.events)==before+1 and publisher.events[-1].lane=='general'
        else:
            assert all(r.status_code==501 and r.json()['status']=='unsupported' and not r.json()['retryable'] for r in responses)
            assert all('source exceeds' not in r.text and 'P0002' not in r.text for r in responses)
            assert len(publisher.events)==before
            assert sql(f"SELECT count(*) FROM public.file_analyses WHERE file_id='{file_id}'")=='0'
            assert sql(f"SELECT count(*) FROM swiftpress_afa_dispatch.events e JOIN public.file_analyses a ON a.id=e.analysis_id WHERE a.file_id='{file_id}'")=='0'
        assert sql(f"SELECT count(*) FROM public.file_analyses WHERE file_id='{file_id}' AND status='processing'")=='0'
        print({'sourceBytes':size,'http':[r.status_code for r in responses],'publications':len(publisher.events)-before,'processing':0})
    # Already-admitted queued work is rejected without resetting identity/results.
    file_id='00000000-0000-0000-0000-000000775202'
    snapshot=sql(f"SELECT row_to_json(a) FROM public.file_analyses a WHERE file_id='{file_id}'")
    sql(f"UPDATE public.order_files SET size_bytes=50000001 WHERE id='{file_id}'")
    before=len(publisher.events)
    response=api.post('/v1/analyze',json={'file_id':file_id},headers=headers)
    assert response.status_code==501 and len(publisher.events)==before
    assert snapshot==sql(f"SELECT row_to_json(a) FROM public.file_analyses a WHERE file_id='{file_id}'")
    print({'existingQueuedAttempt':'unchanged','oversizedRedispatchPublications':0,'database':target})


@pytest.mark.skipif(os.environ.get("AFA_TEST_CONTAINER") not in APPROVED_CONTAINERS, reason="explicit isolated local database opt-in required")
def test_real_postgres_submission_continuation_races_release_and_return():
    verify_disposable_context()
    import re
    assert re.fullmatch(r"afa_v2_[0-9a-f]+", SOURCE), "explicit owned v2 candidate required"
    target='afa_continuation_'+uuid4().hex[:10]
    def sql(statement,database=target):
        result=subprocess.run(['docker','exec','-i',CONTAINER,'psql','-U','postgres','-d',database,'-X','-qAt','-v','ON_ERROR_STOP=1'],input=statement.encode(),capture_output=True,timeout=30)
        assert result.returncode==0,result.stderr.decode()[-1600:]
        return result.stdout.decode().strip()
    sql(f'CREATE DATABASE {target} TEMPLATE {SOURCE};',database='postgres')
    original=(Path(__file__).resolve().parents[3]/'supabase/tests/database/061_durable_analyzer_worker_queue.test.sql').read_text(encoding='utf-8')
    fixture=original[original.index('INSERT INTO public.branches'):original.index('CREATE TEMP TABLE worker_claims')].replace('610','776').replace('061','776')
    sql(fixture+"UPDATE public.order_submissions SET service_code='book_binding' WHERE id::text LIKE '%77610%';")
    sql("INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status) SELECT ('00000000-0000-0000-0000-00000077620'||n)::uuid,'00000000-0000-0000-0000-000000776101',n-5,'registered','sibling.pdf','application/pdf','pdf',1000,'order-files','test/v2/'||n,1,'valid' FROM generate_series(7,8) n;")
    def rpc(name,args):
        values=','.join(str(x) if isinstance(x,int) else "'"+str(x).replace("'","''")+"'" for x in args)
        body=sql("BEGIN;SET LOCAL ROLE service_role;SET LOCAL request.jwt.claims='{\"role\":\"service_role\"}';SELECT public."+name+'('+values+');COMMIT;')
        return json.loads(body) if body else None
    def request(n):return rpc('prepare_file_analysis_dispatch',[f'00000000-0000-0000-0000-00000077620{n}','continuation-race',3,10,10485760])
    requests={n:request(n) for n in [1,7,8,2,3,4,5]}
    assert requests[1]['lanes']==['general'] and requests[7]['lanes']==requests[8]['lanes']==[]
    def claim(n,worker):
        r=requests[n];return rpc('claim_file_analysis_event',[r['analysis_id'],r['event_id'],worker,'continuation-race','general',120,3])
    def continuation(n):
        r=requests[n];return rpc('continue_file_analysis_dispatch',[r['analysis_id'],r['event_id'],'continuation-race',3])
    def complete(context):
        summary=json.dumps({'processor':'book_binding','result':'canonical_pdf_page_count'})
        value=sql("BEGIN;SET LOCAL ROLE service_role;SELECT public.complete_registered_customer_file_analysis_attempt('"+context['analysis_id']+"','"+context['worker_id']+"',1,'"+summary+"'::jsonb,'[]'::jsonb);COMMIT;")
        assert value==context['analysis_id']
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        first=list(pool.map(lambda n:claim(n,f'general-{n}'),[1,2,3,4,5]))
    assert all(x['state']=='claimed' for x in first)
    assert sql("SELECT count(DISTINCT f.submission_id) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.id::text LIKE '%77620%' AND a.status='processing'")=='5'
    assert continuation(1) is None
    complete(first[0]['claim'])
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        successors=list(pool.map(lambda _:continuation(1),range(10)))
    assert all(x['analysis_id']==requests[7]['analysis_id'] and x['event_id']==requests[7]['event_id'] for x in successors)
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        raced=list(pool.map(lambda n:claim(7,f'race-{n}'),range(10)))
    assert sum(x['state']=='claimed' for x in raced)==1
    assert all(x['state'] in {'claimed','parked','busy'} for x in raced)
    second=next(x['claim'] for x in raced if x['state']=='claimed')
    assert continuation(1) is None,'duplicate predecessor cannot wake a sibling while another is processing'
    complete(second)
    # Lost publication is simulated by not sending the returned successor;
    # concurrent exact return requests safely reconcile that same durable ID.
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        returned=list(pool.map(lambda n:continuation(1) if n%2 else request(8),range(10)))
    assert all(x['analysis_id']==requests[8]['analysis_id'] and x['event_id']==requests[8]['event_id'] for x in returned)
    third=claim(8,'stale-third')['claim']
    sql("UPDATE public.file_analyses SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE id='"+third['analysis_id']+"'")
    assert continuation(1) is None,'no autonomous stale analysis discovery'
    recovered=request(8);assert recovered['analysis_id']==third['analysis_id']
    replacement=claim(8,'replacement-third')['claim']
    stale=sql("SELECT CASE WHEN EXISTS(SELECT 1 FROM public.file_analyses WHERE id='"+third['analysis_id']+"' AND worker_id='stale-third') THEN 'unsafe' ELSE 'isolated' END")
    assert stale=='isolated';complete(replacement)
    # Exact original release decrements its attempt; continuation may wake only
    # that now-eligible head, preserving identity rather than scanning globally.
    released=rpc('release_registered_customer_file_analysis_attempt',[first[1]['claim']['analysis_id'],'general-2'])
    assert released['released']
    wake=continuation(2);assert wake['analysis_id']==requests[2]['analysis_id']
    complete(claim(2,'released-replacement')['claim'])
    for context in first[2:]:complete(context['claim'])
    assert continuation(1) is None and continuation(8) is None
    assert sql("SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.id::text LIKE '%77620%' AND a.status='completed'")=='7'
    print({'database':target,'parallelIndependentSubmissions':5,'concurrentSuccessorSelections':10,
        'successorIdentityCount':len({x['analysis_id'] for x in successors}),'duplicateClaimWinners':1,
        'concurrentReturnAndContinuation':10,'completed':7,'originalReleaseAndStaleRecovery':'passed','globalDiscoveryCalls':0})
