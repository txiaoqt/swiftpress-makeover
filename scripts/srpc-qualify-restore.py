"""Qualify the 313 restore before applying the five immutable migration tails."""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "qa-local-evidence/srpc"
SOURCE = "supabase_db_swiftpress-unified-acceptance-20261115"
TARGET = "swiftpress-srpc-canonical-8754d8a"


def acl(expression, default):
    return f"""(SELECT coalesce(jsonb_agg(jsonb_build_array(
      CASE WHEN grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(grantee) END,
      pg_get_userbyid(grantor),privilege_type,is_grantable)
      ORDER BY CASE WHEN grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(grantee) END,
      pg_get_userbyid(grantor),privilege_type,is_grantable),'[]'::jsonb)
      FROM aclexplode(nullif(coalesce({expression},{default}),ARRAY[]::aclitem[])))"""


scope = "(n.nspname='public' OR n.nspname LIKE 'swiftpress%')"
query = f"""SET search_path=pg_catalog;
SELECT jsonb_build_object(
 'functions',(SELECT jsonb_object_agg(n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')',
  jsonb_build_object('owner',pg_get_userbyid(p.proowner),'security',p.prosecdef,'volatility',p.provolatile,
   'config',p.proconfig,'source',md5(replace(p.prosrc,chr(13),'')),
   'acl',{acl('p.proacl', "acldefault('f',p.proowner)")})) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE {scope}),
 'relations',(SELECT jsonb_object_agg(n.nspname||'.'||c.relname,jsonb_build_object(
  'owner',pg_get_userbyid(c.relowner),'kind',c.relkind,'rls',c.relrowsecurity,'force',c.relforcerowsecurity,
  'acl',{acl('c.relacl', "CASE WHEN c.relkind='S' THEN acldefault('s',c.relowner) ELSE acldefault('r',c.relowner) END")}))
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE {scope} AND c.relkind IN ('r','p','v','m','S')),
 'columns',(SELECT jsonb_object_agg(n.nspname||'.'||c.relname||'.'||a.attname,
  {acl('a.attacl', "'{}'::aclitem[]")}) FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace WHERE {scope} AND a.attnum>0 AND NOT a.attisdropped),
 'policies',(SELECT jsonb_object_agg(n.nspname||'.'||c.relname||'.'||p.polname,jsonb_build_object(
  'command',p.polcmd,'permissive',p.polpermissive,'roles',(SELECT jsonb_agg(CASE WHEN x=0 THEN 'PUBLIC' ELSE pg_get_userbyid(x) END ORDER BY CASE WHEN x=0 THEN 'PUBLIC' ELSE pg_get_userbyid(x) END) FROM unnest(p.polroles)x),
  'using',pg_get_expr(p.polqual,p.polrelid),'check',pg_get_expr(p.polwithcheck,p.polrelid)))
  FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE {scope}),
 'schemas',(SELECT jsonb_object_agg(n.nspname,jsonb_build_object('owner',pg_get_userbyid(n.nspowner),
  'acl',{acl('n.nspacl', "acldefault('n',n.nspowner)")})) FROM pg_namespace n WHERE {scope}),
 'roles',(SELECT jsonb_object_agg(rolname,jsonb_build_array(rolsuper,rolinherit,rolcreaterole,rolcreatedb,rolcanlogin,rolreplication,rolbypassrls,rolconnlimit,rolvaliduntil,rolconfig)) FROM pg_roles),
 'memberships',(SELECT jsonb_object_agg(pg_get_userbyid(roleid)||':'||pg_get_userbyid(member)||':'||pg_get_userbyid(grantor),jsonb_build_array(admin_option,inherit_option,set_option)) FROM pg_auth_members),
 'migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations))"""


def snapshot(container, database="postgres"):
    result = subprocess.run(["docker", "exec", "-i", container, "psql", "-U", "postgres", "-d", database,
                             "-X", "-qAt", "-v", "ON_ERROR_STOP=1"], input=query.encode(), capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(result.stderr.decode())
    return json.loads(result.stdout)


def main():
    source, target = snapshot(SOURCE), snapshot(TARGET)
    (OUT / "source-313-security.json").write_text(json.dumps(source, indent=2), encoding="utf-8")
    (OUT / "restored-313-security.json").write_text(json.dumps(target, indent=2), encoding="utf-8")
    comparison = {}
    for category in source:
        a, b = source[category], target[category]
        comparison[category] = {"equal": a == b}
        if isinstance(a, dict) and isinstance(b, dict):
            comparison[category]["source_count"] = len(a)
            comparison[category]["target_count"] = len(b)
            comparison[category]["differences"] = [key for key in sorted(a.keys() | b.keys()) if a.get(key) != b.get(key)]
    (OUT / "restore-security-equivalence.json").write_text(json.dumps(comparison, indent=2), encoding="utf-8")
    print(json.dumps(comparison, indent=2))
    assert all(row["equal"] for row in comparison.values()), "Restored fixture is not equivalent; stop security verification"


if __name__ == '__main__':
    main()
