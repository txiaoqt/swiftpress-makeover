"""Prepare the three immutable SRPC migrations as one atomic release artifact.

No hosted connection support. Verify SQL locally inside a rollback-only catalog
fixture on the exact disconnected SRPC container; original data/journal survives.
The generated bundle requires separate Human authorization before production use.
"""
import hashlib
import json
import re
import subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'qa-local-evidence/srpc'
paths=[ROOT/'supabase/migrations'/name for name in (
 '20261201200000_bound_analysis_status_policy_planning.sql',
 '20261201201000_bound_analysis_dispatch_policy_planning.sql',
 '20261201202000_preserve_srpc_policy_statement_snapshots.sql')]
bodies=[]
records=[]
journal=[]
for path in paths:
    raw=path.read_bytes()
    text=raw.decode('utf-8-sig').replace('\r\n','\n')
    assert text.count('\nBEGIN;\n')==1 and text.rstrip().endswith('COMMIT;')
    body=text.replace('\nBEGIN;\n','\n',1).rstrip()[:-len('COMMIT;')]
    bodies.append(body)
    records.append({'file':path.name,'sha256':hashlib.sha256(raw).hexdigest()})
    escaped=text.replace("'","''")
    journal.append(f"INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES ('{path.name[:14]}','{path.stem[15:]}',ARRAY['{escaped}']);")
preflight="""DO $baseline$ BEGIN
 IF (SELECT count(*) FROM supabase_migrations.schema_migrations)<>318
 OR (SELECT max(version) FROM supabase_migrations.schema_migrations)<>'20261201194500'
 THEN RAISE EXCEPTION 'SRPC atomic bundle requires canonical 318 baseline' USING ERRCODE='55000'; END IF;
END $baseline$;
"""
# Each immutable file originally commits and drops its own ON COMMIT tables.
# Explicitly end those scratch-table lifetimes inside the combined transaction.
cleanup='DROP TABLE pg_temp.srpc_policies_before,pg_temp.srpc_functions_before,pg_temp.srpc_members_before,pg_temp.srpc_tables_before,pg_temp.srpc_schema_before;\n'
bodies=[body+('\n'+cleanup if index<2 else '') for index,body in enumerate(bodies)]
bundle='-- PREPARED ONLY: requires Human Git/deployment authorization.\nBEGIN;\n'+preflight
for body,entry in zip(bodies,journal): bundle+=body+'\n'+entry+'\n'
bundle+='COMMIT;\n'
(OUT/'srpc-policy-bundle.sql').write_text(bundle,encoding='utf-8',newline='\n')

target='swiftpress-srpc-canonical-8754d8a'
info=json.loads(subprocess.check_output(['docker','inspect',target]))[0]
assert info['Id'].startswith('a815604c93f2') and info['HostConfig']['NetworkMode']=='none'
assert not info['HostConfig'].get('PortBindings')
def sql(source):
    r=subprocess.run(['docker','exec','-i',target,'psql','-U','supabase_admin','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1'],input=source.encode(),capture_output=True,timeout=60)
    if r.returncode: raise RuntimeError(r.stderr.decode()[-2000:])
    return r.stdout.decode().strip()
assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations')=='321'
assert sql("SELECT count(*) FROM pg_stat_activity WHERE application_name='psql' AND pid<>pg_backend_pid()")=='0'
snapshot="""SELECT jsonb_build_object('functions',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_proc p),
 'policies',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_policy p),
 'members',(SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m),
 'migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations))"""
before=sql(snapshot)
# Reconstruct only the new policy definitions inside an always-rolled-back test
# transaction. No CASCADE, persistent data deletion, journal edit, or DB reset.
probe='BEGIN; SET LOCAL search_path=pg_catalog;\n'
helpers=[]
for body in bodies[:2]:
    helpers+=re.findall(r'-- Exact original (\w+);.*?CREATE FUNCTION public\.(\w+)\(p_row public\.(\w+)\).*?BEGIN RETURN \(SELECT (.*?) FROM \(SELECT \(p_row\)\.\*\)',body,re.S)
assert len(helpers)==10
for policy,function,table,expr in helpers:
    probe+=f'ALTER POLICY {policy} ON public.{table} USING({expr});\n'
for policy,function,table,expr in helpers:
    probe+=f'DROP FUNCTION public.{function}(public.{table});\n'
probe+='SET LOCAL ROLE postgres;\n'+'\n'.join(bodies)
probe+="\nSELECT count(*) FROM pg_proc WHERE proname LIKE 'swiftpress_srpc_rls_%' AND provolatile='s' AND NOT prosecdef;\nROLLBACK;"
assert sql(probe).splitlines()[-1]=='10'
after=sql(snapshot)
record={'migrations':records,'bundle_sha256':hashlib.sha256(bundle.encode()).hexdigest(),
 'atomic_sql_rollback_replay':True,'catalog_and_journal_restored':before==after,
 'journal_inserts_prepared_only':True,'hosted_execution':False}
(OUT/'atomic-policy-replay.json').write_text(json.dumps(record,indent=2))
assert before==after
print(json.dumps(record,indent=2))
