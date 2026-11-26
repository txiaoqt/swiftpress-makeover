"""Read-only snapshot of retained original QA into the owned disconnected target.

No hosted connections, source shutdown, connection termination or volume removal.
Database contents and credentials are never printed or written into evidence.
"""
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

SOURCE = "supabase_db_swiftpress-unified-acceptance-20261115"
TARGET = "swiftpress-srpc-canonical-8754d8a"
ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "qa-local-evidence/srpc"
EVIDENCE.mkdir(parents=True, exist_ok=True)


def run(arguments, data=None, timeout=120):
    result = subprocess.run(arguments, input=data, capture_output=True, timeout=timeout)
    if result.returncode:
        # Keep restore diagnostics in ignored local evidence, not chat output.
        (EVIDENCE / "restore-error.txt").write_bytes(result.stderr)
        raise RuntimeError("Local restore command failed; inspect ignored restore-error.txt")
    return result.stdout


def sql(container, query):
    installer = "supabase_admin" if container == TARGET else "postgres"
    return run(["docker", "exec", "-i", container, "psql", "-U", installer, "-d", "postgres",
                "-X", "-qAt", "-v", "ON_ERROR_STOP=1"], query.encode()).decode().strip()


info = json.loads(run(["docker", "inspect", TARGET]))[0]
assert info["HostConfig"]["NetworkMode"] == "none" and not info["HostConfig"].get("PortBindings")
assert sql(TARGET, "SHOW cron.launch_active_jobs") == "off"
assert sql(SOURCE, "SELECT count(*) FROM supabase_migrations.schema_migrations") == "313"
assert sql(SOURCE, "SELECT md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),chr(13),''))") == "818fea9656874a0d27a22706b886964b"
repair = sys.argv[1:] == ["--repair-owned-restore-default-acls"]
if not repair:
    assert sql(TARGET, "SELECT to_regclass('supabase_migrations.schema_migrations') IS NULL") == "t", "Target already restored; reuse it, never overwrite"
else:
    assert (EVIDENCE / "restored-baseline.json").exists(), "Only the recorded task-owned restore can be repaired"
    assert json.loads((EVIDENCE / "restored-baseline.json").read_text())["target"] == TARGET
    assert sql(TARGET, "SELECT count(*) FROM pg_stat_activity WHERE application_name='psql' AND pid<>pg_backend_pid()") == "0", "Wait for every test connection to finish"
    assert info["Id"] == "a815604c93f22cfe0c2191c651d0fa255abed68db96602fa670ed140a2ca5989", "Only this task-created disconnected container may be repaired"
    assert any(m.get("Name") == "swiftpress_srpc_canonical_8754d8a" for m in info["Mounts"])
    # pg_restore --clean cannot drop inherited Realtime partition constraints.
    # Only the invalid task-owned copy is replaced; the source remains intact.
    run(["docker", "exec", "-i", TARGET, "psql", "-U", "supabase_admin", "-d", "template1", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
        b"DROP DATABASE postgres WITH (FORCE);\n")
    run(["docker", "exec", "-i", TARGET, "psql", "-U", "supabase_admin", "-d", "template1", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
        b"CREATE DATABASE postgres OWNER postgres TEMPLATE template0;\n")

roles = run(["docker", "exec", SOURCE, "pg_dumpall", "-U", "postgres", "--roles-only", "--no-role-passwords"]).decode()
existing = set(sql(TARGET, "SELECT quote_ident(rolname) FROM pg_roles").splitlines())
roles = "\n".join(line for line in roles.splitlines()
                  if not ((match := re.fullmatch(r"CREATE ROLE (.+);", line)) and match[1] in existing))
sql(TARGET, roles)
# pg_restore creates objects as its installer before ALTER OWNER. Supabase's
# bootstrap installer defaults otherwise add ACL entries not present in the dump.
# Reset only that installer's creation defaults to PostgreSQL defaults before
# restoring; the dump reinstalls the source's declared defaults afterward.
sql(TARGET, """DO $clear$ DECLARE d record; a record; kind text; scope text; BEGIN
 FOR d IN SELECT * FROM pg_default_acl WHERE defaclrole='supabase_admin'::regrole LOOP
  kind:=CASE d.defaclobjtype WHEN 'r' THEN 'TABLES' WHEN 'S' THEN 'SEQUENCES' WHEN 'f' THEN 'FUNCTIONS' WHEN 'T' THEN 'TYPES' WHEN 'n' THEN 'SCHEMAS' END;
  IF kind IS NULL THEN RAISE EXCEPTION 'Unknown default ACL kind'; END IF;
  scope:=CASE WHEN d.defaclnamespace=0 THEN '' ELSE format('IN SCHEMA %I',d.defaclnamespace::regnamespace::text) END;
  FOR a IN SELECT DISTINCT grantee FROM aclexplode(d.defaclacl) WHERE grantee<>0 AND grantee<>d.defaclrole LOOP
   EXECUTE format('ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin %s REVOKE ALL ON %s FROM %I',scope,kind,pg_get_userbyid(a.grantee));
  END LOOP;
 END LOOP;
END $clear$;""")
snapshot = run(["docker", "exec", SOURCE, "pg_dump", "-U", "postgres", "-d", "postgres", "-Fc"])
listing = run(["docker", "exec", "-i", TARGET, "pg_restore", "--list"], snapshot).decode()
if repair and re.search(r" SCHEMA - public ", listing):
    sql(TARGET, "DROP SCHEMA public")
run(["docker", "exec", "-i", TARGET, "pg_restore", "-U", "supabase_admin", "-d", "postgres",
     *([] if repair else ["--clean", "--if-exists"]), "--exit-on-error"], snapshot)
assert sql(TARGET, "SELECT count(*) FROM supabase_migrations.schema_migrations") == "313"
assert sql(TARGET, "SELECT md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),chr(13),''))") == "818fea9656874a0d27a22706b886964b"
result = {"source": SOURCE, "source_database": "postgres", "target": TARGET,
          "network": "none", "published_ports": 0, "cron_launch_active_jobs": "off",
          "migrations": 313, "snapshot_sha256": hashlib.sha256(snapshot).hexdigest(),
          "snapshot_bytes": len(snapshot), "source_modified": False,
          "installer_defaults_cleared_before_restore": True, "repaired_owned_restore": repair}
(EVIDENCE / "restored-baseline.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
print(json.dumps(result, indent=2))
