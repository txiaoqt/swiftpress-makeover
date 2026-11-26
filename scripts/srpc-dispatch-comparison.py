"""SQL-only dispatch comparison; same retained synthetic files, no broker sends.

Adds one new metadata-only file to each existing completed SRPC fixture draft.
Reuses them on rerun. Every measured dispatch transaction rolls back its event.
Original policies are restored to the candidate in finally, without DB reset.
"""
import concurrent.futures
import json
import math
import re
import subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'qa-local-evidence/srpc'
TARGET='swiftpress-srpc-canonical-8754d8a'
info=json.loads(subprocess.check_output(['docker','inspect',TARGET]))[0]
assert info['Id'].startswith('a815604c93f2') and info['HostConfig']['NetworkMode']=='none'
assert not info['HostConfig'].get('PortBindings')
def uid(n): return f'00000000-0000-4000-8000-{n:012d}'
def sql(source):
    r=subprocess.run(['docker','exec','-i',TARGET,'psql','-U','supabase_admin','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1'],input=source.encode(),capture_output=True,timeout=60)
    if r.returncode: raise RuntimeError(r.stderr.decode()[-2000:])
    return r.stdout.decode().strip()
def context(role,subject=None):
    claims={'role':role}
    if subject: claims['sub']=subject
    return f"BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE {role}; SET LOCAL request.jwt.claims='{json.dumps(claims)}'; SET LOCAL statement_timeout='8s';\n"
assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations') in ('320','321')
assert sql("SELECT count(*) FROM pg_stat_activity WHERE application_name='psql' AND pid<>pg_backend_pid()")=='0'
for number in range(1,32):
    fid,sid=uid(303400+number),uid(303100+number)
    count=sql(f"SELECT count(*) FROM public.order_files WHERE id='{fid}'")
    if count=='0':
        upload=json.loads(sql(context('authenticated',uid(303500+number))+f"SELECT public.get_registered_customer_upload_context('{sid}'); ROLLBACK;"))
        path=upload['next_storage_object_name'].replace("'","''")
        sql("BEGIN; SET LOCAL request.jwt.claims='{\"role\":\"service_role\"}';"+
            "INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex) "+
            f"VALUES('{fid}','{sid}',2,'registered','srpc-dispatch.pdf','application/pdf','pdf',1000,'order-files','{path}',1,'valid',repeat('c',64),repeat('c',64)); COMMIT;")
        sql(context('service_role')+f"SELECT public.queue_registered_customer_file_analysis('{fid}'); COMMIT;")
    else:
        assert count=='1'
    assert sql(f"SELECT status FROM public.file_analyses WHERE file_id='{fid}'")=='queued'
snapshot="""SELECT jsonb_build_object('policies',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_policy p),
 'orders',(SELECT count(*) FROM public.orders),'payments',(SELECT count(*) FROM public.payments),
 'inventory',(SELECT count(*) FROM public.inventory_transactions),
 'events',(SELECT count(*) FROM swiftpress_afa_dispatch.events e JOIN public.file_analyses a ON a.id=e.analysis_id WHERE a.file_id BETWEEN '00000000-0000-4000-8000-000000303401' AND '00000000-0000-4000-8000-000000303431'))"""
before=sql(snapshot)
source=(ROOT/'supabase/migrations/20261201201000_bound_analysis_dispatch_policy_planning.sql').read_text()
helpers=re.findall(r'-- Exact original (\w+);.*?CREATE FUNCTION public\.(\w+)\(p_row public\.(\w+)\).*?BEGIN RETURN \(SELECT (.*?) FROM \(SELECT \(p_row\)\.\*\)',source,re.S)
assert len(helpers)==6
candidate='BEGIN; SET LOCAL search_path=pg_catalog;'+''.join(f'ALTER POLICY {p} ON public.{t} USING(public.{f}({t}));' for p,f,t,e in helpers)+'COMMIT;'
original='BEGIN; SET LOCAL search_path=pg_catalog;'+''.join(f'ALTER POLICY {p} ON public.{t} USING({e});' for p,f,t,e in helpers)+'COMMIT;'
def prepare(number):
    result=sql(context('service_role')+'\\timing on\n'+
        (f"SELECT public.prepare_file_analysis_dispatch('{uid(303400+number)}','srpc-dispatch-comparison',3,10,10485760);\n"*3)+
        '\\timing off\nROLLBACK;')
    rows=[json.loads(line) for line in result.splitlines() if line.startswith('{')]
    assert len(rows)==3 and all(r['state']=='queued' and r['file_id']==uid(303400+number) for r in rows)
    assert len({r['event_id'] for r in rows})==1
    return [float(n) for n in re.findall(r'Time: ([\d.]+) ms',result)]
record={'workload':'three rollback-only dispatch preparations per client on same admitted files; no document bytes or broker','results':[]}
try:
    for phase,policies in [('original',original),('corrected',candidate)]:
        sql(policies)
        for level in [1,5,10,15]:
            with concurrent.futures.ThreadPoolExecutor(max_workers=level) as pool:
                samples=[n for group in pool.map(prepare,range(1,level+1)) for n in group]
            ordered=sorted(samples)
            row={'phase':phase,'clients':level,'calls':len(samples),'sql_ms':samples,'p95_ms':ordered[math.ceil(len(ordered)*.95)-1],'max_ms':max(samples)}
            record['results'].append(row)
            print(json.dumps({k:v for k,v in row.items() if k!='sql_ms'}),flush=True)
finally:
    sql(candidate)
    record['policies_and_business_counts_preserved']=before==sql(snapshot)
    (OUT/'dispatch-policy-comparison.json').write_text(json.dumps(record,indent=2))
assert record['policies_and_business_counts_preserved']
