BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(10);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_catalog.pg_class AS c
    JOIN pg_catalog.pg_namespace AS n
      ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
  ),
  40,
  'public application table count remains exactly 40'
);

SELECT ok(
  NOT has_table_privilege('service_role', 'public.file_analyses', 'SELECT')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'INSERT')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'UPDATE')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'DELETE')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'TRUNCATE')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'REFERENCES')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'TRIGGER')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'MAINTAIN'),
  'service_role has no effective direct table privilege on file_analyses'
);

SELECT ok(
  NOT has_table_privilege('service_role', 'public.file_page_analyses', 'SELECT')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'INSERT')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'UPDATE')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'DELETE')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'TRUNCATE')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'REFERENCES')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'TRIGGER')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'MAINTAIN'),
  'service_role has no effective direct table privilege on file_page_analyses'
);

SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$INSERT INTO public.file_analyses DEFAULT VALUES$$,
  '42501',
  NULL,
  'service_role direct INSERT into file_analyses is denied'
);

SELECT throws_ok(
  $$UPDATE public.file_analyses SET status = status WHERE false$$,
  '42501',
  NULL,
  'service_role direct UPDATE of file_analyses is denied'
);

SELECT throws_ok(
  $$DELETE FROM public.file_page_analyses WHERE false$$,
  '42501',
  NULL,
  'service_role direct DELETE from file_page_analyses is denied'
);

SELECT throws_ok(
  $$TRUNCATE TABLE public.file_analyses, public.file_page_analyses$$,
  '42501',
  NULL,
  'service_role direct TRUNCATE of AFA result tables is denied'
);

RESET ROLE;

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS c
    JOIN pg_catalog.pg_namespace AS n
      ON n.oid = c.relnamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(c.relacl, ARRAY[]::aclitem[])
    ) AS acl
    WHERE n.nspname = 'public'
      AND c.relname IN ('file_analyses', 'file_page_analyses')
      AND acl.grantee = 'service_role'::regrole
  ),
  'no direct service_role ACL entry remains on either AFA result table'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM (
      VALUES
        ('public.queue_registered_customer_file_analysis(uuid)'::regprocedure),
        ('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure),
        ('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure),
        ('public.renew_registered_customer_file_analysis_lease(uuid,text,integer)'::regprocedure),
        ('public.recover_stale_registered_customer_file_analyses(integer,integer)'::regprocedure),
        ('public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)'::regprocedure),
        ('public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)'::regprocedure),
        ('public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure),
        ('public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure)
    ) AS required_rpc(signature)
    WHERE has_function_privilege('service_role', signature, 'EXECUTE')
  ),
  9,
  'service_role retains EXECUTE on every analyzer gateway protected RPC'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_analysis_owner'
      AND NOT rolcanlogin
      AND NOT rolsuper
      AND NOT rolbypassrls
  )
  AND NOT has_schema_privilege(
    'swiftpress_file_analysis_owner',
    'public',
    'CREATE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    WHERE membership.roleid = 'swiftpress_file_analysis_owner'::regrole
      AND (membership.inherit_option OR membership.set_option)
  ),
  'swiftpress_file_analysis_owner remains an isolated protected non-login owner'
);

SELECT * FROM finish();

ROLLBACK;
