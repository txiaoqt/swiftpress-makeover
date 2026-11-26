"""Serial permanent SQL regressions against the owned disconnected 318 fixture."""
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONTAINER = "swiftpress-srpc-canonical-8754d8a"
phase = os.environ.get("SRPC_TEST_PHASE", "database")
assert re.fullmatch(r"database(?:-[a-z0-9-]+)?", phase), "Invalid evidence phase"
OUT = ROOT / "qa-local-evidence/srpc" / phase
OUT.mkdir(parents=True, exist_ok=True)
original_policy_mode = os.environ.get("SRPC_ORIGINAL_POLICY_MODE") == "1"
canonical_worker_fixtures = os.environ.get("SRPC_CANONICAL_WORKER_FIXTURES") == "1"
qualified_dispatch_removal = os.environ.get("SRPC_QUALIFIED_DISPATCH_REMOVAL") == "1"
qualified_staging = os.environ.get("SRPC_QUALIFIED_STAGING") == "1"
assert sum((canonical_worker_fixtures, qualified_dispatch_removal, qualified_staging)) <= 1


def execute(source, installer="postgres"):
    return subprocess.run(["docker", "exec", "-i", "-e", "PGOPTIONS=-c swiftpress.cp03a_isolated_tests=on", CONTAINER, "psql", "-U", installer, "-d", "postgres",
                           "-X", "-qAt", "-v", "ON_ERROR_STOP=1"], input=source.encode(), capture_output=True, timeout=180)


snapshot = """SELECT jsonb_build_object(
 'functions',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_proc p WHERE pronamespace NOT IN (SELECT oid FROM pg_namespace WHERE nspname LIKE 'pg_temp%')),
 'policies',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_policy p),
 'memberships',(SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m),
 'relations',(SELECT md5(jsonb_agg(jsonb_build_array(oid,relowner,relacl,relrowsecurity,relforcerowsecurity) ORDER BY oid)::text) FROM pg_class WHERE relpersistence<>'t'),
 'triggers',(SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY oid)::text) FROM pg_trigger t),
 'migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations))"""
info = json.loads(subprocess.check_output(["docker", "inspect", CONTAINER]))[0]
assert info["Id"].startswith("a815604c93f2") and info["HostConfig"]["NetworkMode"] == "none"
assert execute("SELECT count(*) FROM supabase_migrations.schema_migrations").stdout.strip() in (b"318", b"319", b"320", b"321")
before = execute(snapshot)
assert before.returncode == 0
results = []
original_preamble = ""
if original_policy_mode:
    helpers = []
    for name in ("20261201200000_bound_analysis_status_policy_planning.sql", "20261201201000_bound_analysis_dispatch_policy_planning.sql"):
        body = (ROOT / "supabase/migrations" / name).read_text()
        helpers += re.findall(r'-- Exact original (\w+);.*?CREATE FUNCTION public\.(\w+)\(p_row public\.(\w+)\).*?BEGIN RETURN \(SELECT (.*?) FROM \(SELECT \(p_row\)\.\*\)', body, re.S)
    assert len(helpers) == 10
    for policy, function, table, expression in helpers:
        original_preamble += f'ALTER POLICY {policy} ON public.{table} USING({expression});\n'
    for owner, group in (("swiftpress_function_owner", helpers[:4]), ("swiftpress_file_analysis_owner", helpers[4:])):
        original_preamble += f'GRANT {owner} TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres; SET LOCAL ROLE {owner};\n'
        for policy, function, table, expression in group:
            original_preamble += f'DROP FUNCTION public.{function}(public.{table});\n'
        original_preamble += f'RESET ROLE; REVOKE {owner} FROM postgres GRANTED BY postgres;\n'
    # These local-only rows are removed solely inside the test's transaction.
    # Its mandatory ROLLBACK restores the complete candidate journal/catalog.
    original_preamble += "DELETE FROM supabase_migrations.schema_migrations WHERE version IN ('20261201200000','20261201201000','20261201202000');\n"
for path in sorted((ROOT / "supabase/tests/database").glob("*.sql")):
    if sys.argv[1:] and not any(path.name.startswith(prefix) for prefix in sys.argv[1:]):
        continue
    started = time.monotonic()
    try:
        raw = path.read_bytes()
        # The new independent-authority test changes SESSION AUTHORIZATION to
        # authenticator, then uses actual PostgREST roles. Its installer must
        # be able to set session authorization; the test itself selects postgres
        # for fixture setup and retains all protected role/ownership checks.
        installer = "supabase_admin" if path.name[:4] in ('268_', '269_', '270_', '271_', '302_') else "postgres"
        test_source = raw.decode("utf-8-sig")
        fixture_overlay = None
        if qualified_staging:
            assert path.name.startswith('043_'), 'Focused staging-security fixture only'
            installer='supabase_admin'  # No postgres SESSION_USER operator-review exception.
            shared=(ROOT/'supabase/tests/database/302_srpc_analysis_admission_recovery.test.sql').read_text(encoding='utf-8-sig')
            onboarding=shared[shared.index('GRANT swiftpress_super_admin_branch_owner'):shared.index('SELECT ok((SELECT bool_and')]
            for old,new in [('300001','430001'),('300002','430002'),('300011','430011'),('300012','430012')]:
                onboarding=onboarding.replace('00000000-0000-4000-8000-000000'+old,
                    ('00000000-0000-0000-0000-000000' if new.endswith(('001','002')) else '00000000-0000-4000-8000-000000')+new)
            extra="""INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
            SELECT ('00000000-0000-4000-8000-00000043001'||n)::uuid,'authenticated','authenticated','srpc-430-admin-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,2)n;
            INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
            SELECT ('00000000-0000-4000-8000-00000043001'||n)::uuid,'SRPC staging fixture admin','branch_admin',('00000000-0000-0000-0000-00000043000'||n)::uuid,true FROM generate_series(1,2)n;
            """+onboarding+"\nUPDATE public.branches SET is_active=false WHERE id='00000000-0000-0000-0000-000000430002';\n"
            test_source=test_source.replace('INSERT INTO public.order_submissions (',extra+'\nINSERT INTO public.order_submissions (',1)
            fixture_overlay={'kind':'qualified current onboarding and non-operator installer; all 43 original assertions unchanged',
                             'session_user':'supabase_admin','original_source_unchanged':True}
            (OUT/(path.stem+'.qualified.sql')).write_text(test_source,encoding='utf-8')
        if qualified_dispatch_removal:
            assert path.name[:4] in ('273_', '301_'), "Focused dispatch/removal variants only"
            if path.name.startswith('273_'):
                current = execute("SELECT id FROM public.profiles WHERE role='super_admin' AND is_active")
                value = current.stdout.decode().strip()
                assert current.returncode == 0 and re.fullmatch(r'[0-9a-f-]{36}', value)
                old = '00000000-0000-0000-0000-000000273004'
                marker = test_source.index("VALUES('" + old)
                for prefix in ('INSERT INTO auth.users', 'INSERT INTO public.profiles'):
                    start = test_source.rfind(prefix, 0, marker) if prefix.endswith('auth.users') else test_source.index(prefix, marker)
                    end = test_source.index(';', start)
                    statement = test_source[start:end]
                    assert old in statement and 'ON CONFLICT' not in statement
                    test_source = test_source[:end] + ' ON CONFLICT(id) DO NOTHING' + test_source[end:]
                test_source = test_source.replace(old, value)
                fixture_overlay = {"kind": "reuse sole existing active QA Super Admin; no profile mutation",
                                   "identity": value, "assertions_changed": False}
            else:
                grant = 'GRANT swiftpress_super_admin_branch_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;'
                assert execute("SELECT count(*) FROM pg_auth_members WHERE roleid='swiftpress_super_admin_branch_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole").stdout.strip() == b'0'
                test_source = test_source.replace('BEGIN;', 'BEGIN;\n' + grant, 1)
                test_source = test_source.replace('ROLLBACK;', 'REVOKE swiftpress_super_admin_branch_owner FROM postgres GRANTED BY postgres;\nROLLBACK;')
                fixture_overlay = {"kind": "transaction-local NOINHERIT fixture owner membership, revoked before rollback",
                                   "assertions_changed": False}
            (OUT / (path.stem + '.qualified.sql')).write_text(test_source, encoding='utf-8')
        if canonical_worker_fixtures:
            assert path.name[:4] in ('270_', '271_'), "Qualified worker variants only"
            mapping = {}
            for old, service, tier in (
                ('029fe89a-4c9c-4ddb-80aa-639a4b0717c4', 'bw_print', 'bw_quarter'),
                ('bf63fa81-eb62-405d-9d00-0ca68e68af37', 'colored_print', 'colored_minimum'),
            ):
                if old not in test_source:
                    continue
                current = execute(f"SELECT id FROM public.coverage_tiers WHERE service_code='{service}' AND tier_code='{tier}' AND is_active")
                value = current.stdout.decode().strip()
                assert current.returncode == 0 and re.fullmatch(r'[0-9a-f-]{36}', value)
                mapping[old] = {"service": service, "tier": tier, "current_id": value, "replacements": test_source.count(old)}
                test_source = test_source.replace(old, value)
            assert mapping
            if path.name.startswith('271_'):
                # Temporary fault injection must reach only newly persisted page
                # results, not validate unrelated retained QA rows at ADD time.
                old_check = 'ADD CONSTRAINT fix04_query_cancel CHECK(pg_temp.fix04_query_cancel(page_number));'
                assert test_source.count(old_check) == 1
                test_source = test_source.replace(old_check, old_check[:-1] + ' NOT VALID;')
            else:
                old_check = 'ADD CONSTRAINT fix04_test_page_fault CHECK(page_number<>2);'
                assert test_source.count(old_check) == 1
                test_source = test_source.replace(old_check, old_check[:-1] + ' NOT VALID;')
            fixture_overlay = {"kind": "separate qualified fixture variant; original test source unchanged",
                               "coverage_identity_mapping": mapping,
                               "new_row_only_fault_check": True}
            (OUT / (path.stem + '.qualified.sql')).write_text(test_source, encoding='utf-8')
        if original_policy_mode:
            assert re.search(r'ROLLBACK;\s*$', test_source, re.I)
            assert installer == "postgres" or 'SET LOCAL SESSION AUTHORIZATION postgres;' in test_source or qualified_staging
            assert len(re.findall(r'\bCOMMIT\s*;', test_source, re.I)) == 0
            preamble = ('SET LOCAL ROLE postgres;\n' if installer == 'supabase_admin' else '') + original_preamble
            test_source, count = re.subn(r'\bBEGIN;', lambda match: match.group() + '\n' + preamble, test_source, count=1)
            assert count == 1
        result = execute(test_source, installer)
        output = result.stdout.decode(errors="replace")
        errors = result.stderr.decode(errors="replace")
        (OUT / (path.stem + ".txt")).write_text(output + "\n" + errors, encoding="utf-8")
        assertions = re.findall(r"^(?:not )?ok \d+[^\n]*", output, re.M)
        failures = [line for line in assertions if line.startswith("not ok")]
        plans = re.findall(r"^1\.\.(\d+)", output, re.M)
        plan_ok = len(plans) == 1 and int(plans[0]) == len(assertions)
        row = {"file": path.name, "sha256": hashlib.sha256(raw).hexdigest(), "assertions": len(assertions),
               "passing": sum(line.startswith("ok") for line in assertions), "failures": failures,
               "skips": sum(bool(re.search(r"#\s*skip", line, re.I)) for line in assertions),
               "plan_ok": plan_ok, "exit_code": result.returncode, "installer": installer,
               "original_policy_fixture": original_policy_mode,
               "fixture_overlay": fixture_overlay,
               "executed_sql_sha256": hashlib.sha256(test_source.encode()).hexdigest(),
               "seconds": round(time.monotonic()-started, 3)}
        row["passed"] = result.returncode == 0 and not failures and plan_ok
        if result.returncode:
            row["error"] = errors[-2000:]
    except subprocess.TimeoutExpired:
        row = {"file": path.name, "passed": False, "blocked": "180-second local runner budget exceeded"}
    results.append(row)
    print(json.dumps({key: row[key] for key in ("file", "passed", "assertions", "seconds") if key in row}), flush=True)
    (OUT / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
after = execute(snapshot)
preservation = {"before": json.loads(before.stdout), "after": json.loads(after.stdout), "unchanged": before.stdout == after.stdout}
(OUT / "catalog-preservation.json").write_text(json.dumps(preservation, indent=2), encoding="utf-8")
print(json.dumps({"files": len(results), "passing_files": sum(row["passed"] for row in results),
                  "failing_files": [row["file"] for row in results if not row["passed"]], "catalog_unchanged": preservation["unchanged"]}), flush=True)
