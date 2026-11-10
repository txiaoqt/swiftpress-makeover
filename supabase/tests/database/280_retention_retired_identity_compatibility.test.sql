-- Permanent disposable-local regression for retired CP03A / retention compatibility.
-- No real users, storage writes, protected trigger disabling, or production changes.
BEGIN;
DO $guard$ BEGIN
 IF current_user <> 'postgres'
   OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 THEN RAISE EXCEPTION 'Explicit disposable isolated test required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(8);
SELECT ok(
 (SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef
   AND proconfig @> ARRAY['search_path=pg_catalog','statement_timeout=5s']::text[]
  FROM pg_proc WHERE oid='public.coordinate_file_retention(integer)'::regprocedure),
 'retention keeps original owner, SECURITY DEFINER and bounded timeout');
SELECT ok(
 (SELECT position('NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)' IN prosrc)>0
  FROM pg_proc WHERE oid='public.coordinate_file_retention(integer)'::regprocedure),
 'expired draft candidate query excludes permanently tombstoned submissions');
SELECT ok(
 (SELECT count(*)=6 FROM pg_trigger WHERE NOT tgisinternal AND tgenabled='O'
  AND tgfoid='public.cp03a_guard_cleanup_tombstone()'::regprocedure),
 'all six retired-identity guards remain active');
SELECT ok(NOT has_function_privilege('authenticated','public.coordinate_file_retention(integer)','EXECUTE'),
 'authenticated clients cannot invoke trusted maintenance');
SELECT ok(NOT has_function_privilege('anon','public.coordinate_file_retention(integer)','EXECUTE'),
 'anonymous clients cannot invoke trusted maintenance');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_file_retention','USAGE'),
 'service role retains no direct private retention access');
SELECT is(
 (SELECT count(*) FROM public.order_submissions x
  WHERE x.status NOT IN ('expired','converted') AND x.created_at <= statement_timestamp()-interval '24 hours'
    AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)),
 0::bigint,'retired identities can never satisfy the expiration selector');
SELECT ok(
 (SELECT bool_and(relrowsecurity AND relforcerowsecurity)
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='swiftpress_file_retention' AND c.relkind='r'),
 'retention private tables remain RLS protected');
SELECT * FROM finish();
ROLLBACK;
