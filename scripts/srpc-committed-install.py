"""Verify the prepared atomic bundle on the owned closure database, never hosted."""
import hashlib
import json
import subprocess
import time
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'qa-local-evidence/srpc/closure'
TARGET = 'swiftpress-srpc-closure-8754d8a'

def command(args, source=None):
    return subprocess.run(args, input=source, capture_output=True, timeout=90)

def sql(source, check=True):
    result = command(['docker', 'exec', '-i', TARGET, 'psql', '-U', 'postgres', '-d',
                      'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1'], source.encode())
    if check and result.returncode:
        raise RuntimeError(result.stderr.decode()[-3000:])
    return result

info = json.loads(subprocess.check_output(['docker', 'inspect', TARGET]))[0]
assert info['Config']['Labels']['swiftpress.task'] == 'srpc-closure'
assert json.loads(subprocess.check_output(['docker', 'network', 'inspect', info['HostConfig']['NetworkMode']]))[0]['Internal']
artifact = (OUT.parent / 'srpc-policy-bundle.sql').read_bytes()
bundle = artifact.decode('utf-8-sig').replace('\r\n', '\n').encode()
expected = json.loads((OUT.parent / 'atomic-policy-replay.json').read_text())['bundle_sha256']
assert hashlib.sha256(bundle).hexdigest() == expected
text = bundle.decode()
prefix, end, suffix = text.rpartition('COMMIT;')
assert end and not suffix.strip()
snapshot = """SELECT jsonb_build_object(
 'functions',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_proc p),
 'policies',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY oid)::text) FROM pg_policy p),
 'members',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members p),
 'ledger',(SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY version)::text) FROM supabase_migrations.schema_migrations p))"""
count = sql('SELECT count(*) FROM supabase_migrations.schema_migrations').stdout.strip()
observations = []
if count == b'318':
    assert sql('SELECT count(*) FROM supabase_migrations.schema_migrations').stdout.strip() == b'318'
    before = sql(snapshot).stdout
    failed = sql(prefix + "DO $probe$ BEGIN RAISE EXCEPTION 'SRPC deliberate precommit rollback probe'; END $probe$;\nCOMMIT;", False)
    assert failed.returncode and b'SRPC deliberate precommit rollback probe' in failed.stderr
    assert sql(snapshot).stdout == before
    args = ['docker', 'exec', '-i', TARGET, 'psql', '-U', 'postgres', '-d', 'postgres',
            '-X', '-qAt', '-v', 'ON_ERROR_STOP=1']
    # Observe the real transaction while its final guard has passed but before commit.
    process = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    process.stdin.write((prefix + "SELECT pg_sleep(3);\nCOMMIT;\n").encode())
    process.stdin.close()
    observations = []
    while process.poll() is None:
        observations.append(json.loads(sql("""SELECT jsonb_build_object(
          'migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations),
          'helpers',(SELECT count(*) FROM pg_proc WHERE proname LIKE 'swiftpress_srpc_rls_%'),
          'volatile',(SELECT count(*) FROM pg_proc WHERE proname LIKE 'swiftpress_srpc_rls_%' AND provolatile='v'))""").stdout))
        time.sleep(.1)
    assert process.returncode == 0, process.stderr.read().decode()[-3000:]
    assert any(o['migrations'] == 318 and o['helpers'] == 0 for o in observations)
    assert all(o['volatile'] == 0 and (o['migrations'], o['helpers']) in {(318, 0), (321, 10)} for o in observations)
    assert sql("SELECT count(*) FROM pg_proc WHERE proname LIKE 'swiftpress_srpc_rls_%' AND provolatile='s' AND NOT prosecdef").stdout.strip() == b'10'
else:
    assert count == b'321'
    # The first execution reached the CLI assertion after all install assertions.
    # Preserve that completed installation; never reinstall to repair a tooling check.
    assert (OUT / 'migration-list.txt').exists()
ledger = json.loads(sql("SELECT json_agg(json_build_object('version',version,'name',name,'source_md5',md5(statements[1]),'statements',cardinality(statements)) ORDER BY version) FROM supabase_migrations.schema_migrations WHERE version>'20261201194500'").stdout)
for entry in ledger:
    path = next((ROOT / 'supabase/migrations').glob(entry['version'] + '_*.sql'))
    source = path.read_bytes().decode('utf-8-sig').replace('\r\n', '\n')
    assert entry['statements'] == 1 and entry['source_md5'] == hashlib.md5(source.encode()).hexdigest()
private = json.loads((ROOT / 'node_modules/.cache/srpc-closure/private.json').read_text())
password = private['database_password']
url = 'postgresql://postgres:' + quote(password, safe='') + '@127.0.0.1:58482/postgres?sslmode=disable'
cli = str(ROOT / 'node_modules/@supabase/cli-windows-x64/bin/supabase.exe')
record = {'bundle_normalized_sha256': expected, 'bundle_artifact_sha256': hashlib.sha256(artifact).hexdigest(), 'deliberate_failure_rolled_back_catalog_and_ledger': True,
          'committed_install': True, 'observer_samples': observations,
          'no_visible_volatile_intermediate': True, 'ledger': ledger,
          'supabase_cli': {}, 'resumed_after_cli_connection_failure': count == b'321', 'hosted_execution': False}
(OUT / 'committed-install.json').write_text(json.dumps(record, indent=2))
cli_results = {}
for name, args in [('migration-list', ['migration', 'list']), ('push-dry-run', ['db', 'push', '--dry-run', '--skip-vault'])]:
    result = command([cli, *args, '--db-url', url])
    output = (result.stdout + result.stderr).decode(errors='replace').replace(password, '[synthetic-password]').replace(url, '[loopback-database]')
    (OUT / (name + '.txt')).write_text(output)
    cli_results[name] = result.returncode
    assert result.returncode == 0, output[-2000:]
assert 'up to date' in (OUT / 'push-dry-run.txt').read_text().lower()
record['supabase_cli'] = cli_results
(OUT / 'committed-install.json').write_text(json.dumps(record, indent=2))
print(json.dumps(record))
