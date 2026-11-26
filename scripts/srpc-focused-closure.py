"""Focused snapshot and low-load reporting probes on the owned closure copy."""
import json
import re
import subprocess
import time
import uuid
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'qa-local-evidence/srpc/closure'
TARGET='swiftpress-srpc-closure-8754d8a'
ARGS=['docker','exec','-i',TARGET,'psql','-U','supabase_admin','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-v','VERBOSITY=verbose']
def sql(source,check=True):
    r=subprocess.run(ARGS,input=source.encode(),capture_output=True,timeout=45)
    if check and r.returncode: raise RuntimeError(r.stderr.decode()[-1800:])
    return r
info=json.loads(subprocess.check_output(['docker','inspect',TARGET]))[0]
assert info['Config']['Labels']['swiftpress.task']=='srpc-closure'
assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations').stdout.strip()==b'321'
if '--reporting-profile' in sys.argv:
    actor=sql("SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1").stdout.decode().strip()
    source="BEGIN; SET LOCAL track_functions='all'; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; "
    source+=f"SET LOCAL request.jwt.claims='{json.dumps({'role':'authenticated','sub':actor})}'; SET LOCAL statement_timeout='5s';\n\\timing on\nSELECT md5(public.get_super_admin_reports(NULL,current_date-30,current_date)::text);\n\\timing off\nRESET ROLE; RESET SESSION AUTHORIZATION; SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM (SELECT schemaname,funcname,calls,total_time,self_time FROM pg_stat_xact_user_functions WHERE calls>0 ORDER BY total_time DESC) x; ROLLBACK;"
    result=sql(source,False)
    (OUT/'reporting-function-profile.txt').write_bytes(result.stdout+result.stderr)
    print(json.dumps({'exit_code':result.returncode,'sql_ms':[float(n) for n in re.findall(rb'Time: ([\d.]+) ms',result.stdout)]}));raise SystemExit(0)
if '--reporting-plan' in sys.argv:
    assert not (OUT/'reporting-plan.json').exists(),'Preserve completed plan evidence'
    actors=json.loads(sql("SELECT jsonb_build_object('super',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1),'branch',(SELECT p.id FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id WHERE p.role='branch_admin' AND p.is_active AND b.is_active ORDER BY p.id LIMIT 1))").stdout)
    started=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())
    record={'dataset':json.loads(sql("SELECT jsonb_build_object('branches',(SELECT count(*) FROM public.branches),'orders',(SELECT count(*) FROM public.orders),'payments',(SELECT count(*) FROM public.payments))").stdout),'representative_acceptance':False,'roles':{}}
    for kind in ('branch','super'):
        call="public.get_branch_admin_reports(current_date-30,current_date)" if kind=='branch' else "public.get_super_admin_reports(NULL,current_date-30,current_date)"
        source="BEGIN; LOAD 'auto_explain'; SET LOCAL auto_explain.log_min_duration='100ms'; SET LOCAL auto_explain.log_analyze=true; SET LOCAL auto_explain.log_buffers=true; SET LOCAL auto_explain.log_timing=false; SET LOCAL auto_explain.log_nested_statements=true; SET LOCAL auto_explain.log_format=json; "
        source+=f"SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims='{json.dumps({'role':'authenticated','sub':actors[kind]})}'; SET LOCAL statement_timeout='5s';\n\\timing on\n"
        source+=('\n'.join('SELECT md5(('+call+')::text);' for _ in range(3)))+"\n\\timing off\nROLLBACK;"
        result=sql(source,False)
        (OUT/(kind+'-report-warm.txt')).write_bytes(result.stdout+result.stderr)
        record['roles'][kind]={'exit_code':result.returncode,'three_sql_ms':[float(n) for n in re.findall(rb'Time: ([\d.]+) ms',result.stdout)]}
        if result.returncode: break
    logs=subprocess.run(['docker','logs','--since',started,TARGET],capture_output=True,timeout=30)
    (OUT/'reporting-nested-plans.txt').write_bytes(logs.stdout+logs.stderr)
    (OUT/'reporting-plan.json').write_text(json.dumps(record,indent=2));print(json.dumps(record));raise SystemExit(0)
if '--recovery-fences' in sys.argv:
    evidence=OUT/'recovery-fences.json'
    assert not evidence.exists(),'Preserve completed evidence; do not repeat'
    original=(ROOT/'supabase/tests/database/302_srpc_analysis_admission_recovery.test.sql').read_text(encoding='utf-8-sig')
    setup=original[:original.index('SELECT ok((SELECT bool_and')]
    setup+=original[original.index('INSERT INTO public.order_submissions'):original.index('CREATE FUNCTION pg_temp.srpc_error')]
    setup=setup.replace('300','305').replace("'book_binding'","'colored_print'")
    setup+="""
    INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,started_at,completed_at)
    VALUES('00000000-0000-4000-8000-000000305301','00000000-0000-4000-8000-000000305201','colored_print','completed','historical-v4',1,now(),now());
    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT '00000000-0000-4000-8000-000000305301',1,id,tier_code,display_name,true,0,4.5,4.5,'{"algorithm_version":"colored-printable-color-v4"}'::jsonb
    FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active LIMIT 1;
    COMMIT;
    """
    checkpoint=OUT/'recovery-fences-checkpoint.json'
    resumed=checkpoint.exists()
    if not resumed:
        assert sql("SELECT count(*) FROM public.branches WHERE id='00000000-0000-4000-8000-000000305001'").stdout.strip()==b'0'
        (OUT/'recovery-fences-setup.sql').write_text(setup)
        sql(setup)
    def service(call):
        return sql("BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE service_role; SET LOCAL request.jwt.claims='{\"role\":\"service_role\"}'; "+call+"; COMMIT;").stdout.decode().strip()
    def customer(call,timeout='5s',check=True):
        return sql("BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims='{\"role\":\"authenticated\",\"sub\":\"00000000-0000-4000-8000-000000305013\"}'; SET LOCAL statement_timeout='"+timeout+"'; "+call+"; COMMIT;",check)
    file_b='00000000-0000-4000-8000-000000305203'
    submission='00000000-0000-4000-8000-000000305101'
    if resumed:
        claim=json.loads(checkpoint.read_text())
    else:
        aid=service(f"SELECT public.queue_registered_customer_file_analysis('{file_b}')")
        assert aid==service(f"SELECT public.queue_registered_customer_file_analysis('{file_b}')")
        assert sql(f"SELECT count(*) FROM swiftpress_afa_dispatch.events WHERE analysis_id='{aid}'").stdout.strip()==b'0'
        # Admission has committed. A different transaction blocks stale reconciliation.
        holder=subprocess.Popen(ARGS,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        holder.stdin.write(f"BEGIN; SELECT id FROM public.order_submissions WHERE id='{submission}' FOR UPDATE;\n\\echo srpc-parent-locked\nSELECT pg_sleep(3); ROLLBACK;".encode());holder.stdin.close()
        while True:
            line=holder.stdout.readline()
            assert line,'Parent-lock holder failed before handshake'
            if b'srpc-parent-locked' in line: break
        failed=customer(f"SELECT public.requeue_registered_customer_stale_colored_analyses('{submission}')",'100ms',False)
        assert failed.returncode and b'statement timeout' in failed.stderr,failed.stderr
        holder.stdout.read();holder.wait(timeout=10)
        assert sql(f"SELECT status||':'||(SELECT count(*) FROM swiftpress_afa_dispatch.events WHERE analysis_id=a.id) FROM public.file_analyses a WHERE id='{aid}'").stdout.strip()==b'queued:0'
        dispatch=json.loads(service(f"SELECT public.prepare_file_analysis_dispatch('{file_b}','srpc-closure-fences',3,10,10485760)"))
        claim=json.loads(service(f"SELECT public.claim_file_analysis_event('{aid}','{dispatch['event_id']}','srpc-independent','srpc-closure-fences','general',120,3)"))
        assert claim['state']=='claimed',claim
        checkpoint.write_text(json.dumps({'state':claim['state']}))
    # Independent processing of a newly validated file is allowed. It cannot
    # make the historical obsolete predecessor an authoritative quote input.
    quote=customer(f"SELECT public.calculate_registered_customer_colored_print_cost('{submission}')",check=False)
    (OUT/'obsolete-quote-rejection.txt').write_bytes(quote.stderr)
    assert quote.returncode and (b'55000' in quote.stderr or b'P0002' in quote.stderr),quote.stderr
    stale=customer(f"SELECT public.requeue_registered_customer_stale_colored_analyses('{submission}')")
    assert stale.stdout.strip()==b'1',stale.stdout
    predecessor=json.loads(service("SELECT public.prepare_file_analysis_dispatch('00000000-0000-4000-8000-000000305201','srpc-closure-fences',3,10,10485760)"))
    second=json.loads(service(f"SELECT public.claim_file_analysis_event('{predecessor['analysis_id']}','{predecessor['event_id']}','srpc-competitor','srpc-closure-fences','general',120,3)"))
    assert second['state']!='claimed',second
    assert sql(f"SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id='{submission}' AND a.status='processing'").stdout.strip()==b'1'
    # Isolate the obsolete-version rejection from the unfinished sibling gate.
    # Use the existing second synthetic customer's single-file draft and the
    # accepted frozen V5 fixture, then change only its algorithm version.
    one='00000000-0000-4000-8000-000000305102'
    page='00000000-0000-4000-8000-000000305302'
    sql(f"""BEGIN; SET LOCAL request.jwt.claims='{{"role":"service_role"}}';
      UPDATE public.order_submissions SET paper_size='a4',colored_paper_stock='c2s_glossy_150',quantity=1 WHERE id='{one}';
      INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
      VALUES('{page}','00000000-0000-4000-8000-000000305202','colored_print','completed','colored-printable-color-v5',1,'{{"algorithm_version":"colored-printable-color-v5"}}',now(),now());
      INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
      SELECT '{page}',1,id,tier_code,display_name,true,0,4.5,4.5,
      '{{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}}'::jsonb
      FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active LIMIT 1; COMMIT;""")
    actor_prefix="BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims='{\"role\":\"authenticated\",\"sub\":\"00000000-0000-4000-8000-000000305014\"}'; "
    positive=sql(actor_prefix+f"SELECT public.calculate_registered_customer_colored_print_cost('{one}'); COMMIT;",False)
    (OUT/'accepted-version-control.txt').write_bytes(positive.stdout+positive.stderr)
    assert positive.returncode==0,positive.stderr
    sql(f"BEGIN; SET LOCAL request.jwt.claims='{{\"role\":\"service_role\"}}'; UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{{algorithm_version}}','\"colored-printable-color-v4\"') WHERE file_analysis_id='{page}'; COMMIT;")
    obsolete=sql(actor_prefix+f"SELECT public.calculate_registered_customer_colored_print_cost('{one}'); COMMIT;",False)
    (OUT/'obsolete-version-only-rejection.txt').write_bytes(obsolete.stderr)
    assert obsolete.returncode and b'55000' in obsolete.stderr,obsolete.stderr
    record={'passed':True,'lost_admission_same_identity':True,'admission_creates_no_event':True,
        'stale_reconciliation_statement_timeout':True,'admission_survived_stale_abort':True,
        'independent_valid_sibling_claim_allowed':True,'obsolete_quote_denied':True,
        'stale_predecessor_requeued':True,'single_active_analysis_preserved':True,
        'accepted_v5_positive_control':True,'v4_only_change_rejected_by_calculator':True,
        'worker_state':claim['state'],'competitor_state':second['state'],
        'scope':'Real PostgreSQL contracts with synthetic historical metadata; no document bytes or broker delivery'}
    evidence.write_text(json.dumps(record,indent=2));print(json.dumps(record));raise SystemExit(0)
if (OUT/'statement-snapshot.json').exists() and (OUT/'reporting-probes.json').exists():
    assert json.loads((OUT/'statement-snapshot.json').read_text())['passed']
    print('Reusing completed snapshot/reporting probes; no tests repeated')
    raise SystemExit(0)
fixture=ROOT/'node_modules/.cache/srpc-closure/snapshot-fixture.json'
if fixture.exists():
    ids=json.loads(fixture.read_text())
else:
    ids={'profile':str(uuid.uuid4()),'submission':str(uuid.uuid4())}
    source=f"""BEGIN;
    INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES('{ids['profile']}','authenticated','authenticated','snapshot-{ids['profile']}@example.invalid','',now(),'{{}}','{{}}',now(),now());
    INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('{ids['profile']}','SRPC snapshot customer','customer',true);
    INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
    SELECT '{ids['submission']}',id,'{ids['profile']}','book_binding','registered','draft',now()
    FROM public.branches WHERE is_active AND staff_onboarding->>'state'='completed' ORDER BY id LIMIT 1;
    COMMIT;"""
    sql(source);fixture.write_text(json.dumps(ids))
claims=json.dumps({'role':'authenticated','sub':ids['profile']})
predicate="public.swiftpress_srpc_rls_e51dcf0edc40(f)"
row=json.dumps({'submission_id':ids['submission'],'storage_scope':'registered'})
prefix=f"BEGIN; SET LOCAL ROLE swiftpress_function_owner; SET LOCAL request.jwt.claims='{claims}'; "
assert sql(prefix+f"SELECT {predicate} FROM jsonb_populate_record(NULL::public.order_files,'{row}') f; ROLLBACK;").stdout.strip()==b't'
source=prefix+f"SET LOCAL application_name='srpc-statement-snapshot'; WITH gate AS MATERIALIZED (SELECT pg_sleep(5),jsonb_populate_record(NULL::public.order_files,'{row}') f) SELECT public.swiftpress_srpc_rls_e51dcf0edc40(gate.f) FROM gate; ROLLBACK;"
process=subprocess.Popen(ARGS,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
process.stdin.write(source.encode());process.stdin.close()
try:
    waiting=False
    for attempt in range(8):
        waiting=sql("SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE application_name='srpc-statement-snapshot' AND wait_event='PgSleep')").stdout.strip()==b't'
        if waiting: break
        time.sleep(.1)
    assert waiting,'Do not claim concurrency unless the statement snapshot is acquired'
    sql(f"UPDATE public.profiles SET is_active=false WHERE id='{ids['profile']}'")
    stdout=process.stdout.read();stderr=process.stderr.read();process.wait(timeout=15)
    assert process.returncode==0,stderr.decode()
    assert stdout.strip()==b't',stdout
    assert sql(prefix+f"SELECT {predicate} FROM jsonb_populate_record(NULL::public.order_files,'{row}') f; ROLLBACK;").stdout.strip()==b'f'
finally:
    sql(f"UPDATE public.profiles SET is_active=true WHERE id='{ids['profile']}'")
(OUT/'statement-snapshot.json').write_text(json.dumps({'passed':True,'concurrent_active_profile_revocation':True,
    'calling_statement_retained_snapshot':True,'next_statement_denied':True,'only_synthetic_profile_changed':True},indent=2))

# A first low-load probe is deliberately required before any mixed workload.
# Retained fixture contains no orders/payments; these timings are diagnostic,
# never representative reporting acceptance or a reason for speculative tuning.
actors=json.loads(sql("SELECT jsonb_build_object('super',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1),'branch',(SELECT p.id FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id WHERE p.role='branch_admin' AND p.is_active AND b.is_active ORDER BY p.id LIMIT 1),'orders',(SELECT count(*) FROM public.orders),'payments',(SELECT count(*) FROM public.payments))").stdout)
record={'dataset':{'orders':actors['orders'],'payments':actors['payments']},'representative_acceptance':False,'probes':{}}
for kind in ('branch','super'):
    call="public.get_branch_admin_reports(current_date-30,current_date)" if kind=='branch' else "public.get_super_admin_reports(NULL,current_date-30,current_date)"
    source=f"BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims='{json.dumps({'role':'authenticated','sub':actors[kind]})}'; SET LOCAL statement_timeout='5s';\n\\timing on\nSELECT {call};\n\\timing off\nROLLBACK;"
    r=sql(source,False)
    (OUT/(kind+'-report-probe.txt')).write_bytes(r.stdout+r.stderr)
    timings=re.findall(rb'Time: ([\d.]+) ms',r.stdout)
    record['probes'][kind]={'exit_code':r.returncode,'sql_ms':float(timings[-1]) if timings else None,
        'error':r.stderr.decode()[-1800:] if r.returncode else None}
    (OUT/'reporting-probes.json').write_text(json.dumps(record,indent=2))
    if r.returncode:
        record['stopped_before_mixed_load']='First protected reporting boundary failed; no higher concurrency attempted'
        break
record['remaining']='Representative nonempty financial/report dataset and genuine worker/broker mixed workload remain unverified'
(OUT/'reporting-probes.json').write_text(json.dumps(record,indent=2))
print(json.dumps(record))
