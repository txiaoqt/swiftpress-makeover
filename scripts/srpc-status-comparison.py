"""Compare original/corrected RLS plans on the same retained synthetic rows.

Local disconnected QA only. Restores candidate policies in finally; no fixture,
volume or database recreation. Uses actual PostgREST session/role identities.
"""
import concurrent.futures
import json
import math
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'qa-local-evidence/srpc'
TARGET = 'swiftpress-srpc-canonical-8754d8a'
MIGRATION = ROOT / 'supabase/migrations/20261201200000_bound_analysis_status_policy_planning.sql'
info = json.loads(subprocess.check_output(['docker','inspect',TARGET]))[0]
assert info['Id'].startswith('a815604c93f2') and info['HostConfig']['NetworkMode']=='none'
assert not info['HostConfig'].get('PortBindings')

def sql(source):
    result = subprocess.run(['docker','exec','-i',TARGET,'psql','-U','supabase_admin','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1'],input=source.encode(),capture_output=True,timeout=60)
    if result.returncode: raise RuntimeError(result.stderr.decode()[-2000:])
    return result.stdout.decode()

assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations').strip() in ('319','320','321')
assert sql("SELECT count(*) FROM pg_stat_activity WHERE application_name='psql' AND pid<>pg_backend_pid()").strip()=='0'
source=MIGRATION.read_text()
helpers=re.findall(r'-- Exact original (\w+);.*?CREATE FUNCTION public\.(\w+)\(p_row public\.(\w+)\).*?BEGIN RETURN \(SELECT (.*?) FROM \(SELECT \(p_row\)\.\*\)',source,re.S)
assert len(helpers)==4
candidate='BEGIN; SET LOCAL search_path=pg_catalog;'+''.join(f'ALTER POLICY {policy} ON public.{table} USING(public.{fn}({table}));' for policy,fn,table,expr in helpers)+'COMMIT;'
baseline='BEGIN; SET LOCAL search_path=pg_catalog;'+''.join(f'ALTER POLICY {policy} ON public.{table} USING({expr});' for policy,fn,table,expr in helpers)+'COMMIT;'
snapshot="SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_policy p"
before=sql(snapshot)

def read(number):
    subject=f'00000000-0000-4000-8000-{303500+number:012d}'
    submission=f'00000000-0000-4000-8000-{303100+number:012d}'
    text=sql("BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; "
             f"SET LOCAL request.jwt.claims='{{\"role\":\"authenticated\",\"sub\":\"{subject}\"}}'; "
             "SET LOCAL statement_timeout='8s';\n\\timing on\n"+
             (f"SELECT public.get_registered_customer_file_analysis_status('{submission}');\n"*3)+
             "\\timing off\nROLLBACK;")
    results=[json.loads(line) for line in text.splitlines() if line.startswith('{')]
    assert len(results)==3 and all(r['submission_id']==submission and r['files'][0]['analysis']['status']=='completed' for r in results)
    return [float(x) for x in re.findall(r'Time: ([\d.]+) ms',text)]

record={'workload':'same completed synthetic metadata; 3 status reads/client; no analyzer/cloud/browser timing','levels':[1,5,10,15],'results':[]}
try:
    for phase,policies in [('original',baseline),('corrected',candidate)]:
        sql(policies)
        for level in record['levels']:
            with concurrent.futures.ThreadPoolExecutor(max_workers=level) as pool:
                samples=[value for group in pool.map(read,range(1,level+1)) for value in group]
            ordered=sorted(samples)
            row={'phase':phase,'clients':level,'reads':len(samples),'sql_ms':samples,'p95_ms':ordered[math.ceil(len(ordered)*.95)-1],'max_ms':max(samples)}
            record['results'].append(row)
            print(json.dumps({k:v for k,v in row.items() if k!='sql_ms'}),flush=True)
finally:
    sql(candidate)
    record['candidate_policies_restored']=before==sql(snapshot)
    (OUT/'status-policy-comparison.json').write_text(json.dumps(record,indent=2))
assert record['candidate_policies_restored']
