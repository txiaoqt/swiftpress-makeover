"""Advance only the owned SRPC clone; preserve every retained QA database/volume.

Run after srpc-restore-local-qa.py qualifies the disconnected original-QA restore.
This uses psql, not a hosted connection or Supabase CLI migration runner.
"""
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONTAINER = "swiftpress-srpc-canonical-8754d8a"
DATABASE = "postgres"
EVIDENCE = ROOT / "qa-local-evidence" / "srpc"
EVIDENCE.mkdir(parents=True, exist_ok=True)


def sql(statement):
    result = subprocess.run(
        ["docker", "exec", "-i", CONTAINER, "psql", "-U", "postgres", "-d", DATABASE,
         "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
        input=statement.encode("utf-8"), capture_output=True, timeout=90,
    )
    if result.returncode:
        raise RuntimeError(result.stderr.decode("utf-8", errors="replace"))
    return result.stdout.decode("utf-8").strip()


sources = {path.name[:14]: path for path in sorted((ROOT / "supabase/migrations").glob("*.sql"))
           if path.name[:14] <= "20261201194500"}
versions = set(sql("SELECT version FROM supabase_migrations.schema_migrations ORDER BY version").splitlines())
assert len(sources) == 318 and versions <= sources.keys(), "Canonical baseline drift; stop"
missing = sorted(sources.keys() - versions)
assert set(missing) <= {"20261201191000", "20261201191100", "20261201192000", "20261201193100", "20261201194500"}, "Unexpected missing history; stop"
record = {"container": CONTAINER, "database": DATABASE, "runner": "psql", "before": len(versions), "applied": []}
try:
    for version in missing:
        path = sources[version]
        raw = path.read_bytes()
        source = raw.decode("utf-8-sig")
        # Each canonical migration supplies its own transaction and drift guards.
        sql(source)
        # Explicit local ledger record, never presented as a CLI installation.
        quoted = source.replace("'", "''")
        sql(f"INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES ('{version}','{path.stem[15:]}',ARRAY['{quoted}'])")
        record["applied"].append({"version": version, "sha256": hashlib.sha256(raw).hexdigest()})
    record["after"] = int(sql("SELECT count(*) FROM supabase_migrations.schema_migrations"))
    assert record["after"] == 318
except Exception as error:
    record["blocked"] = str(error)
    raise
finally:
    (EVIDENCE / "local-baseline.json").write_text(json.dumps(record, indent=2), encoding="utf-8")
    print(json.dumps(record, indent=2))
