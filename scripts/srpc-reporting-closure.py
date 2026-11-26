"""Guarded SQL-only reporting comparison; never starts a browser or external worker."""
import hashlib
import importlib.util
import json
import re
import subprocess
import sys
import concurrent.futures
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'qa-local-evidence/srpc/closure/reporting-correction'
TARGET = 'swiftpress-srpc-closure-8754d8a'
POLICY = """ALTER POLICY branch_inventory_sa5_reporting_view_select ON public.branch_inventory
USING ((CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::name)
       AND (SELECT public.is_super_admin()));"""
MIGRATION = '20261201203000_bound_super_admin_inventory_report_authorization.sql'


def owned():
    info = json.loads(subprocess.check_output(['docker', 'inspect', TARGET]))[0]
    assert info['Config']['Labels']['swiftpress.task'] == 'srpc-closure'
    assert info['Id'].startswith('be399ef347a6378182aba8987961da0bf51')


def revocation():
    assert not (OUT / 'revocation.json').exists(), 'Retain completed revocation evidence'
    before = json.loads(sql("SELECT to_jsonb(p) FROM public.profiles p WHERE role='super_admin' AND is_active LIMIT 1").stdout)
    actor = before['id']
    claims = json.dumps({'sub': actor, 'role': 'authenticated'})
    assert json.loads(sql("SELECT count(*) FROM supabase_migrations.schema_migrations").stdout) == 322
    probe = "BEGIN; SET LOCAL application_name='srpc-report-revocation'; SET LOCAL statement_timeout='5s'; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; "
    probe += "SET LOCAL request.jwt.claims='" + claims + "'; SELECT pg_sleep(3),jsonb_array_length(public.get_super_admin_reports(NULL,current_date-1,current_date)->'inventory_status'); ROLLBACK;"
    revoked = False
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
            pending = pool.submit(sql, probe)
            for _ in range(30):
                sleeping = sql("SELECT count(*) FROM pg_stat_activity WHERE application_name='srpc-report-revocation' AND wait_event='PgSleep'").stdout.strip() == b'1'
                if sleeping:
                    break
                time.sleep(0.1)
            assert sleeping, 'Observe the calling statement before committing revocation'
            revoked = True  # Restore even if the mutation's response is uncertain.
            result = sql("UPDATE public.profiles SET is_active=false WHERE id='" + actor + "' AND is_active RETURNING id")
            assert result.returncode == 0 and actor.encode() in result.stdout
            ongoing = pending.result()
        assert ongoing.returncode == 0, ongoing.stderr.decode()[-1200:]
        next_statement = sql("BEGIN; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims='" + claims + "'; SELECT public.get_super_admin_reports(NULL,current_date-1,current_date); ROLLBACK;")
        assert next_statement.returncode != 0 and b'Active Super Admin required' in next_statement.stderr
        (OUT / 'revocation-ongoing.txt').write_bytes(ongoing.stdout + ongoing.stderr)
        (OUT / 'revocation-next-statement.txt').write_bytes(next_statement.stdout + next_statement.stderr)
    finally:
        if revoked:
            # Restore this owned QA actor exactly, including the timestamp changed
            # by the revocation. Only its timestamp-maintenance trigger is paused
            # within this restore transaction; no authorization trigger is disabled.
            timestamp = before['updated_at'].replace("'", "''")
            result = sql("BEGIN; ALTER TABLE public.profiles DISABLE TRIGGER set_profiles_updated_at; UPDATE public.profiles SET is_active=true,updated_at='" + timestamp + "' WHERE id='" + actor + "'; ALTER TABLE public.profiles ENABLE TRIGGER set_profiles_updated_at; COMMIT;")
            assert result.returncode == 0, result.stderr.decode()
    after = json.loads(sql("SELECT to_jsonb(p) FROM public.profiles p WHERE id='" + actor + "'").stdout)
    assert before == after, 'Restore the retained QA profile exactly'
    record = {'ongoing_statement_uses_original_snapshot': True, 'next_statement_revoked': True,
        'concurrent_revocation_observed_during_pg_sleep': True, 'owned_qa_profile_restored_exactly': True,
        'no_source_or_benchmark_database_profile_mutation': True, 'no_authorization_trigger_disabled': True}
    (OUT / 'revocation.json').write_text(json.dumps(record, indent=2), encoding='utf-8')
    print(json.dumps(record))


def mixed():
    assert not (OUT / 'mixed.json').exists(), 'Retain completed mixed-workload proof'
    assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations').stdout.strip() == b'322'
    actor = sql("SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1").stdout.decode().strip()
    report = "BEGIN; SET LOCAL application_name='srpc-mixed-report'; SET LOCAL statement_timeout='5s'; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; "
    report += "SET LOCAL request.jwt.claims='" + json.dumps({'sub': actor, 'role': 'authenticated'}) + "';\n"
    for _ in range(6):
        report += "\\timing on\nSELECT md5(public.get_super_admin_reports(NULL,current_date-30,current_date)::text);\n\\timing off\nSELECT pg_sleep(0.2);\n"
    report += 'ROLLBACK;'
    original = (ROOT / 'supabase/tests/database/302_srpc_analysis_admission_recovery.test.sql').read_text(encoding='utf-8')
    worker = original.split('-- Independent, frozen pre-correction predicates;')[0]
    worker = worker.replace('BEGIN;', "BEGIN; SET LOCAL application_name='srpc-mixed-worker';", 1)
    # Small QA-only scheduling gaps make independent-backend overlap observable;
    # these are not worker latency/throughput measurements or runtime settings.
    worker = worker.replace('SELECT is(', 'SELECT pg_sleep(0.1);\nSELECT is(')
    worker += '\nSELECT * FROM finish(); ROLLBACK;'
    (OUT / 'mixed-worker.sql').write_text(worker, encoding='utf-8')
    overlap = False
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        worker_future = pool.submit(sql, worker)
        report_future = pool.submit(sql, report)
        while not (worker_future.done() and report_future.done()):
            active = sql("SELECT count(*) FROM pg_stat_activity WHERE application_name IN ('srpc-mixed-report','srpc-mixed-worker') AND state='active'").stdout.strip()
            overlap |= active == b'2'
            time.sleep(0.1)
        worker_result, report_result = worker_future.result(), report_future.result()
    (OUT / 'mixed-worker.txt').write_bytes(worker_result.stdout + worker_result.stderr)
    (OUT / 'mixed-report.txt').write_bytes(report_result.stdout + report_result.stderr)
    assert worker_result.returncode == report_result.returncode == 0
    assert b'not ok ' not in worker_result.stdout and overlap
    timings = [float(x) for x in re.findall(rb'Time: ([\d.]+) ms', report_result.stdout)]
    assert len(timings) == 6
    record = {'independent_backends_observed_active_together': overlap,
        'protected_worker_assertions': len(re.findall(rb'^ok \d+', worker_result.stdout, re.M)),
        'report_reads': len(timings), 'report_sql_ms': timings, 'all_pass': True,
        'fixture_and_installer_changes_rolled_back': True,
        'limits': 'Focused two-backend SQL overlap, populated retained inventory and disposable two-file worker flow; no broker, real bytes, cloud saturation or production-capacity claim'}
    (OUT / 'mixed.json').write_text(json.dumps(record, indent=2), encoding='utf-8')
    print(json.dumps(record))


def install():
    assert (OUT / 'comparison.json').exists(), 'Require measured equal-result proof first'
    assert not (OUT / 'installation.json').exists(), 'Never repeat a committed install'
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location('srpc_catalog', ROOT / 'scripts/srpc-qualify-restore.py')
    catalog = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(catalog)
    before = catalog.snapshot(TARGET)
    assert before['migrations'] == 321
    source = (ROOT / 'supabase/migrations' / MIGRATION).read_text(encoding='utf-8').replace('\r\n', '\n')
    ledger = "INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES('20261201203000','bound_super_admin_inventory_report_authorization',ARRAY['" + source.replace("'", "''") + "']);\nCOMMIT;"
    bundle = source.removesuffix('\n').removesuffix('COMMIT;') + ledger + '\n'
    (OUT / 'installation.sql').write_text(bundle, encoding='utf-8')
    result = sql(bundle)
    (OUT / 'installation.txt').write_bytes(result.stdout + result.stderr)
    assert result.returncode == 0, result.stderr.decode()[-1500:]
    after = catalog.snapshot(TARGET)
    key = 'public.branch_inventory.branch_inventory_sa5_reporting_view_select'
    old_predicate = before['policies'][key]['using']
    new_predicate = after['policies'][key]['using']
    before['policies'][key]['using'] = new_predicate
    before['migrations'] = 322
    assert before == after, 'Only the one predicate and additive ledger row may change'
    record = {'committed': True, 'migrations': 322, 'old_predicate': old_predicate,
        'new_predicate': new_predicate, 'catalog_unchanged_except_one_predicate_and_ledger': True,
        'migration_sha256': hashlib.sha256(source.encode()).hexdigest(),
        'original_atomic_three_migrations_unchanged': True}
    (OUT / 'installation.json').write_text(json.dumps(record, indent=2), encoding='utf-8')
    test = ROOT / 'supabase/tests/database/303_srpc_reporting_statement_authorization.test.sql'
    result = sql(test.read_text(encoding='utf-8'))
    (OUT / 'test303.txt').write_bytes(result.stdout + result.stderr)
    assert result.returncode == 0 and b'not ok ' not in result.stdout, result.stderr.decode()[-1500:]
    assert catalog.snapshot(TARGET) == after, 'Permanent test must restore catalog exactly'
    print(json.dumps(record, indent=2))


def sql(source, timeout=180):
    result = subprocess.run(['docker', 'exec', '-i', TARGET, 'psql', '-U', 'supabase_admin',
        '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1'],
        input=source.encode(), capture_output=True, timeout=timeout)
    return result


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    owned()
    if '--install' in sys.argv:
        install()
        return
    if '--revocation' in sys.argv:
        revocation()
        return
    if '--mixed' in sys.argv:
        mixed()
        return
    assert not (OUT / 'comparison.json').exists(), 'Retain completed reporting comparison'
    pre = sql("SELECT jsonb_build_object('versions',(SELECT count(*) FROM supabase_migrations.schema_migrations),"
        "'actor',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1),"
        "'predicate',(SELECT pg_get_expr(polqual,polrelid) FROM pg_policy WHERE polrelid='public.branch_inventory'::regclass "
        "AND polname='branch_inventory_sa5_reporting_view_select'))")
    assert pre.returncode == 0, pre.stderr.decode()
    preflight = json.loads(pre.stdout)
    assert preflight['versions'] == 321
    assert preflight['predicate'] == "((CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::name) AND is_super_admin())"
    original = (ROOT / 'supabase/tests/database/185_super_admin_reporting_and_export.test.sql').read_text(encoding='utf-8-sig')
    setup = original[original.index('ALTER TABLE public.branches DISABLE TRIGGER USER;'):original.index("SELECT set_config('request.jwt.claim.sub'")]
    # Reuse the sole existing active Super Admin without changing that row.
    setup = setup.replace('00000000-0000-0000-0000-000000185015', preflight['actor'])
    setup = setup.replace('ON CONFLICT(id) DO UPDATE SET full_name=excluded.full_name,role=excluded.role,branch_id=excluded.branch_id,is_active=excluded.is_active;', 'ON CONFLICT(id) DO NOTHING;')
    source = "BEGIN; SET LOCAL statement_timeout='5s'; SET LOCAL track_functions='all';\n"
    source += "CREATE TEMP TABLE srpc_trigger_states AS SELECT tgrelid,tgname,tgenabled FROM pg_trigger WHERE NOT tgisinternal AND tgrelid IN (SELECT oid FROM pg_class WHERE relnamespace='public'::regnamespace);\n"
    source += setup
    # Permanent historical report fixtures use disabled USER triggers for setup.
    # Restore every original trigger state before any measurement/assertion.
    source += """DO $restore$ DECLARE r record; BEGIN FOR r IN SELECT * FROM srpc_trigger_states LOOP
      EXECUTE format('ALTER TABLE %s %s TRIGGER %I',r.tgrelid::regclass,
        CASE r.tgenabled WHEN 'D' THEN 'DISABLE' WHEN 'A' THEN 'ENABLE ALWAYS'
          WHEN 'R' THEN 'ENABLE REPLICA' ELSE 'ENABLE' END,r.tgname);
    END LOOP; END $restore$;
    CREATE TEMP TABLE srpc_reports(phase text,scope text,iteration int,ms numeric,body jsonb);
    CREATE TEMP TABLE srpc_profiles(phase text,functions jsonb);
    GRANT INSERT,SELECT ON srpc_reports,srpc_profiles TO authenticated;
    """
    scopes = ('all', '00000000-0000-0000-0000-000000185001', '00000000-0000-0000-0000-000000185002')
    for phase in ('baseline', 'candidate'):
        if phase == 'candidate':
            source += POLICY + '\n'
        source += "SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;\n"
        source += "SET LOCAL request.jwt.claims='" + json.dumps({'sub': preflight['actor'], 'role': 'authenticated'}) + "';\n"
        # One report per statement: the five-second probe budget must not apply
        # to an aggregate loop containing twelve separate report executions.
        for scope in scopes:
            for iteration in range(4):
                branch = 'NULL' if scope == 'all' else "'" + scope + "'::uuid"
                source += f"""DO $measure$ DECLARE started timestamptz; result jsonb;
        BEGIN
            started:=clock_timestamp();
            result:=public.get_super_admin_reports({branch},'2026-09-01','2026-09-01');
            INSERT INTO srpc_reports VALUES('{phase}','{scope}',{iteration},extract(epoch FROM clock_timestamp()-started)*1000,result #- '{{report,generated_at}}');
        END $measure$;
        """
        source += f"""
        RESET ROLE; RESET SESSION AUTHORIZATION;
        INSERT INTO srpc_profiles SELECT '{phase}',coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM
          (SELECT funcname,calls,total_time,self_time FROM pg_stat_xact_user_functions WHERE calls>0 ORDER BY funcname) x;
        """
    source += """SELECT jsonb_build_object('reports_equal',NOT EXISTS(
        SELECT 1 FROM srpc_reports b JOIN srpc_reports c USING(scope,iteration)
        WHERE b.phase='baseline' AND c.phase='candidate' AND b.body IS DISTINCT FROM c.body),
        'measurements',(SELECT jsonb_agg(to_jsonb(x)) FROM (SELECT phase,scope,iteration,ms,md5(body::text) hash FROM srpc_reports ORDER BY phase,scope,iteration) x),
        'profiles',(SELECT jsonb_agg(to_jsonb(x)) FROM srpc_profiles x),
        'golden_reports',(SELECT jsonb_agg(to_jsonb(x)) FROM (SELECT scope,body FROM srpc_reports WHERE phase='baseline' AND iteration=1) x),
        'dataset',jsonb_build_object('branches',(SELECT count(*) FROM public.branches),'orders',(SELECT count(*) FROM public.orders),
          'payments',(SELECT count(*) FROM public.payments),'inventory_balances',(SELECT count(*) FROM public.branch_inventory),
          'inventory_movements',(SELECT count(*) FROM public.inventory_transactions)));
        ROLLBACK;
    """
    (OUT / 'comparison.sql').write_text(source, encoding='utf-8')
    result = sql(source)
    (OUT / 'comparison.txt').write_bytes(result.stdout + result.stderr)
    assert result.returncode == 0, result.stderr.decode()[-1800:]
    record = json.loads(result.stdout.strip().splitlines()[-1])
    assert record['reports_equal'], 'All report fields must remain equal'
    assert record['dataset']['orders'] >= 6 and record['dataset']['payments'] >= 8
    record['fixture'] = {'source': 'Permanent Test 185 setup only; original assertions/source unchanged',
        'source_sha256': hashlib.sha256(original.encode()).hexdigest(),
        'existing_super_admin_unchanged': True, 'all_original_trigger_states_restored_before_reads': True,
        'all_check_unique_foreign_key_constraints_retained': True, 'mandatory_rollback': True,
        'limits': 'Synthetic multi-service financial/stock mix; not production-scale throughput or write-workflow acceptance'}
    (OUT / 'comparison.json').write_text(json.dumps(record, indent=2), encoding='utf-8')
    print(json.dumps({k: v for k, v in record.items() if k not in ('golden_reports', 'profiles')}, indent=2))


if __name__ == '__main__':
    main()
