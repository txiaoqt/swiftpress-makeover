-- Isolated disposable PostgreSQL regression. No Storage API or live data.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres'
 OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 THEN RAISE EXCEPTION 'Explicit disposable local test required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(7);
SELECT ok(
 (SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef
  AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']
  FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure),
 'private legacy path due retains owner, security and volatility');
SELECT ok(
 (SELECT position('SELECT 1 FROM public.order_submissions guard_submission WHERE guard_submission.id::text=split_part(p_path' IN prosrc)>0
  AND position('public.order_submissions s WHERE s.id::text=split_part(p_path' IN prosrc)=0
  FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure),
 'legacy initial deadline alias no longer collides with PL/pgSQL record s');
SELECT ok(NOT has_function_privilege('anon','swiftpress_abandoned_draft_discovery.legacy_path_due(text)','EXECUTE'),'anonymous excluded');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_abandoned_draft_discovery.legacy_path_due(text)','EXECUTE'),'customer excluded');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_abandoned_draft_discovery.legacy_path_due(text)','EXECUTE'),'service can only access authorized outer RPC');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE'),'public schema CREATE remains locked');
-- Exercise actual function's first expression without creating fake orders.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
CREATE TEMP TABLE legacy277_temp_init(n integer);
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.legacy277_probe() RETURNS timestamptz LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.legacy_path_due('not-a-valid-file-path')
$f$;
REVOKE ALL ON FUNCTION pg_temp.legacy277_probe() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.legacy277_probe() TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT is(pg_temp.legacy277_probe(),NULL::timestamptz,'empty unmatched path returns NULL without record alias error');
SELECT * FROM finish();
ROLLBACK;
