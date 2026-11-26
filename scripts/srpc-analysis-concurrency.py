"""Isolated PostgreSQL RPC concurrency/fault proof, not cloud/user-load acceptance.

Only synthetic Book Binding metadata is created; no document bytes, payments,
broker messages or production connections. At most five SQL worker claims run
together. Current onboarding and authenticator authority remain enforced.
"""
import concurrent.futures
import json
import math
import re
import subprocess
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "qa-local-evidence/srpc"
TARGET = "swiftpress-srpc-canonical-8754d8a"
samples = []


def uid(number):
    return f"00000000-0000-4000-8000-{number:012d}"


def sql(statement, role=None, subject=None, operation=None, timeout="8s", allow_error=False):
    claims = {"role": role}
    if subject:
        claims["sub"] = subject
    prefix = "BEGIN;"
    if role:
        prefix += f" SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE {role}; SET LOCAL request.jwt.claims='{json.dumps(claims)}';"
    prefix += f" SET LOCAL statement_timeout='{timeout}'; SET LOCAL lock_timeout='8s';"
    source = prefix + "\n\\timing on\n" + statement + ";\n\\timing off\nROLLBACK;\n"
    # Explicit writes request COMMIT through a sentinel controlled by this script.
    if statement.endswith(" /*commit*/"):
        source = source.replace("\nROLLBACK;", "\nCOMMIT;")
    started = time.monotonic()
    result = subprocess.run(["docker", "exec", "-i", TARGET, "psql", "-U", "supabase_admin", "-d", "postgres",
                             "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-v", "VERBOSITY=verbose"],
                            input=source.encode(), capture_output=True, timeout=40)
    text = result.stdout.decode(errors="replace")
    if result.returncode:
        error = result.stderr.decode(errors="replace")
        if allow_error:
            return re.search(r"ERROR:\s+([A-Z0-9]{5}):", error).group(1)
        raise RuntimeError(error[-1800:])
    timings = re.findall(r"Time: ([\d.]+) ms", text)
    if operation:
        samples.append({"operation": operation, "sql_ms": float(timings[-1]),
                        "wall_ms": round((time.monotonic()-started)*1000, 3)})
    return "\n".join(line for line in text.splitlines() if not line.startswith("Time:")).strip()


def service(statement, operation=None, **kwargs):
    return sql(statement + " /*commit*/", "service_role", operation=operation, **kwargs)


def customer(number, statement, operation=None):
    return sql(statement, "authenticated", uid(303500+number), operation)


def call_prepare(number):
    return json.loads(service(f"SELECT public.prepare_file_analysis_dispatch('{uid(303200+number)}','srpc-concurrency',3,10,10485760)", "prepare"))


def claim(event, worker):
    return json.loads(service(f"SELECT public.claim_file_analysis_event('{event['analysis_id']}','{event['event_id']}',"
                             f"'{worker}','srpc-concurrency','general',120,3)", "claim"))


info = json.loads(subprocess.check_output(["docker", "inspect", TARGET]))[0]
assert info["HostConfig"]["NetworkMode"] == "none" and not info["HostConfig"].get("PortBindings")
assert sql("SELECT count(*) FROM supabase_migrations.schema_migrations") in ("318", "319", "320", "321")
assert sql("SELECT count(*) FROM pg_stat_activity WHERE application_name='psql' AND pid<>pg_backend_pid()") == "0", "Wait for regression suite to finish"
if (OUT / "analysis-concurrency.json").exists():
    prior = json.loads((OUT / "analysis-concurrency.json").read_text())
    assert prior.get("passed"), "Preserve incomplete evidence; review before resuming"
    print("Reusing completed concurrency evidence; no tests repeated")
    raise SystemExit(0)
assert sql(f"SELECT count(*) FROM public.branches WHERE id='{uid(303001)}'") == "0", "Synthetic fixture already exists; do not recreate"

# Reuse current, guarded fixture construction; no relaxed onboarding or RLS.
fixture = (ROOT / "supabase/tests/database/302_srpc_analysis_admission_recovery.test.sql").read_text()
fixture = fixture[:fixture.index("SELECT ok((SELECT bool_and")].replace("300", "303")
fixture += """
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-'||lpad((303500+n)::text,12,'0'))::uuid,'authenticated','authenticated',
 'srpc-concurrency-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,32)n;
INSERT INTO public.profiles(id,full_name,role,is_active)
SELECT ('00000000-0000-4000-8000-'||lpad((303500+n)::text,12,'0'))::uuid,'SRPC synthetic customer '||n,'customer',true FROM generate_series(1,32)n;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
SELECT ('00000000-0000-4000-8000-'||lpad((303100+n)::text,12,'0'))::uuid,'00000000-0000-4000-8000-000000303001',
 ('00000000-0000-4000-8000-'||lpad((303500+n)::text,12,'0'))::uuid,'book_binding','registered','draft',now() FROM generate_series(1,32)n;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex)
SELECT ('00000000-0000-4000-8000-'||lpad((303200+n)::text,12,'0'))::uuid,
 ('00000000-0000-4000-8000-'||lpad((303100+n)::text,12,'0'))::uuid,1,'registered','srpc.pdf','application/pdf','pdf',1000,'order-files',
 format('registered/%s/%s/1',('00000000-0000-4000-8000-'||lpad((303500+n)::text,12,'0'))::uuid,('00000000-0000-4000-8000-'||lpad((303100+n)::text,12,'0'))::uuid),
 1,'valid',repeat('a',64),repeat('a',64) FROM generate_series(1,32)n;
COMMIT;
"""
setup = subprocess.run(["docker", "exec", "-i", TARGET, "psql", "-U", "supabase_admin", "-d", "postgres", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
                       input=fixture.encode(), capture_output=True, timeout=40)
assert setup.returncode == 0, setup.stderr.decode()[-1800:]
business_before = sql("SELECT jsonb_build_array((SELECT count(*) FROM public.orders),(SELECT count(*) FROM public.payments),(SELECT count(*) FROM public.inventory_transactions))")
report = {"target": TARGET, "kind": "real isolated PostgreSQL RPCs; synthetic document metadata; no broker/byte processing", "levels": []}
try:
    offset = 0
    for clients in [1, 5, 10, 15]:
        numbers = list(range(offset+1, offset+clients+1))
        barrier = threading.Barrier(clients)

        def request(number):
            barrier.wait(timeout=10)
            context = json.loads(customer(number, f"SELECT public.get_registered_customer_upload_context('{uid(303100+number)}')", "upload_context"))
            assert [file["id"] for file in context["files"]] == [uid(303200+number)]
            # This durable admission response may be lost; the next authorized
            # read must find queued intent before dispatch is repeated.
            service(f"SELECT public.queue_registered_customer_file_analysis('{uid(303200+number)}')", "admission")
            state = json.loads(customer(number, f"SELECT public.get_registered_customer_file_analysis_status('{uid(303100+number)}')", "status"))
            assert state["files"][0]["analysis"]["status"] == "queued"
            return call_prepare(number)

        started = time.monotonic()
        with concurrent.futures.ThreadPoolExecutor(max_workers=clients) as pool:
            events = list(pool.map(request, numbers))
        assert len({event["analysis_id"] for event in events}) == clients
        assert len({event["event_id"] for event in events}) == clients
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            duplicate = list(pool.map(lambda worker: claim(events[0], worker), ["srpc-race-a", "srpc-race-b"]))
        assert sum(row["state"] == "claimed" for row in duplicate) == 1
        first_owner = next(row["claim"] for row in duplicate if row["state"] == "claimed")
        completed = 0
        for start in range(0, len(events), 5):
            batch = events[1:5] if start == 0 else events[start:start+5]
            owners = [first_owner] if start == 0 else []
            with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
                rows = list(pool.map(lambda pair: claim(pair[1], f"srpc-worker-{pair[0]+(1 if start == 0 else 0)}"), enumerate(batch)))
            assert all(row["state"] == "claimed" for row in rows)
            owners.extend(row["claim"] for row in rows)
            assert len(owners) <= 5
            for owner in owners:
                service(f"SELECT public.complete_registered_customer_file_analysis_attempt('{owner['analysis_id']}','{owner['worker_id']}',1,"
                        "'{\"processor\":\"book_binding\",\"result\":\"canonical_pdf_page_count\"}'::jsonb,'[]'::jsonb)", "completion")
                state = json.loads(service(f"SELECT public.get_registered_customer_file_analysis_state('{owner['analysis_id']}')", "state"))
                assert state["status"] == "completed"
            completed += len(owners)
        report["levels"].append({"concurrent_clients": clients, "analyses": clients, "duplicate_claim_winners": 1,
                                 "completed": completed, "wall_seconds": round(time.monotonic()-started, 3)})
        print(json.dumps(report["levels"][-1]), flush=True)
        offset += clients

    # A real parent lock forces a PostgreSQL cancellation, then rollback-safe
    # recovery. The holder touches only the reserved synthetic submission.
    holder = subprocess.Popen(["docker", "exec", "-i", TARGET, "psql", "-U", "supabase_admin", "-d", "postgres", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    ready = threading.Event()
    def read_holder():
        for line in holder.stdout:
            if line.strip() == "SRPC_LOCKED": ready.set(); return
    threading.Thread(target=read_holder, daemon=True).start()
    try:
        holder.stdin.write(f"BEGIN; SELECT id FROM public.order_submissions WHERE id='{uid(303132)}' FOR UPDATE; SELECT 'SRPC_LOCKED';\n")
        holder.stdin.flush()
        assert ready.wait(5), "Synthetic parent lock did not become ready"
        code = service(f"SELECT public.queue_registered_customer_file_analysis('{uid(303232)}')", timeout="100ms", allow_error=True)
        assert code == "57014"
        assert sql(f"SELECT count(*) FROM public.file_analyses WHERE file_id='{uid(303232)}'") == "0"
    finally:
        holder.stdin.write("ROLLBACK;\n\\q\n"); holder.stdin.flush()
        holder.communicate(timeout=10)
    service(f"SELECT public.queue_registered_customer_file_analysis('{uid(303232)}')")
    assert sql(f"SELECT count(*) FROM public.file_analyses WHERE file_id='{uid(303232)}'") == "1"
    assert sql("SELECT jsonb_build_array((SELECT count(*) FROM public.orders),(SELECT count(*) FROM public.payments),(SELECT count(*) FROM public.inventory_transactions))") == business_before
    report["parent_contention"] = {"cancellation": "57014", "rows_after_abort": 0, "rows_after_recovery": 1}
    report["business_counts_unchanged"] = True
    report["passed"] = True
except Exception as error:
    report["passed"] = False
    report["error"] = str(error)
    raise
finally:
    report["timings"] = {}
    for operation in sorted({row["operation"] for row in samples}):
        values = sorted(row["sql_ms"] for row in samples if row["operation"] == operation)
        report["timings"][operation] = {"calls": len(values), "sql_p95_ms": values[math.ceil(len(values)*0.95)-1], "sql_max_ms": max(values)}
    report["samples"] = samples
    (OUT / "analysis-concurrency.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
