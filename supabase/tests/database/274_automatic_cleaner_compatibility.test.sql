-- Focused rollback-only checks. Requires the accepted local predecessor plus
-- 20261201171500. No provider I/O, deletion or activation, even in this test.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable local test context required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(30);
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
CREATE TEMP TABLE cleaner273_init(n integer);
-- A temporary wrapper exercises the actual private helper without permanent
-- EXECUTE grants or exposing a financial classifier to browser/service roles.
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cleaner273_payment(status text,provider text,exceptional boolean,metadata jsonb)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_file_retention.noncollectible_payment($1,$2,$3,$4)
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_payment(text,text,boolean,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_payment(text,text,boolean,jsonb) TO postgres;
CREATE FUNCTION pg_temp.cleaner273_dispatched(id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.delete_was_dispatched($1)
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_dispatched(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_dispatched(uuid) TO postgres;
CREATE FUNCTION pg_temp.cleaner273_clear_dispatch() RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET dispatched_at=NULL WHERE execution_id='00000000-0000-4000-8000-000000273040'
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_clear_dispatch() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_clear_dispatch() TO postgres;
CREATE FUNCTION pg_temp.cleaner273_delete_attempt() RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 DELETE FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id='00000000-0000-4000-8000-000000273040'
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_delete_attempt() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_delete_attempt() TO postgres;
CREATE FUNCTION pg_temp.cleaner273_tamper_manifest() RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET manifest='{}' WHERE file_id='00000000-0000-4000-8000-000000273030'
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_tamper_manifest() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_tamper_manifest() TO postgres;
CREATE FUNCTION pg_temp.cleaner273_outcome() RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT outcome FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id='00000000-0000-4000-8000-000000273040'
$f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_outcome() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_outcome() TO postgres;
CREATE FUNCTION pg_temp.cleaner273_prepare() RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$ SELECT public.prepare_automatic_file_cleanup() $f$;
REVOKE ALL ON FUNCTION pg_temp.cleaner273_prepare() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.cleaner273_prepare() TO postgres;
RESET ROLE;
CREATE TEMP TABLE cleaner273_resolution AS SELECT jsonb_build_object(
 'noncollectible_resolution_reference','Synthetic authoritative resolution 273',
 'noncollectible_resolved_by','00000000-0000-4000-8000-000000273001',
 'noncollectible_resolved_at','2026-01-01T00:00:00+00:00') m;
SELECT ok(pg_temp.cleaner273_payment('failed','paymongo',false,m),'documented noncollectible failure may be cleaned') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('pending','paymongo',false,m),'pending remains protected') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('successful','paymongo',false,m),'successful abandoned receipt remains protected') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',true,m),'exceptional remains protected') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','other',false,m),'unknown provider remains protected') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,'{}'),'failure/age is not resolution');
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m-'noncollectible_resolution_reference'),'reference required') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m-'noncollectible_resolved_by'),'actor required') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m-'noncollectible_resolved_at'),'timestamp required') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m||'{"noncollectible_resolved_at":"nonsense"}'),'malformed timestamp fails closed') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m||'{"noncollectible_resolved_by":"unknown"}'),'malformed actor fails closed') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment('failed','paymongo',false,m||'{"noncollectible_resolution_reference":" "}'),'blank reference fails closed') FROM cleaner273_resolution;
SELECT ok(NOT pg_temp.cleaner273_payment(NULL,NULL,NULL,NULL),'null evidence fails closed');
SELECT ok(NOT has_function_privilege('anon','public.prepare_automatic_file_cleanup()','EXECUTE'),'anonymous cannot prepare');
SELECT ok(NOT has_function_privilege('authenticated','public.prepare_automatic_file_cleanup()','EXECUTE'),'customer cannot prepare');
SELECT ok(has_function_privilege('service_role','public.prepare_automatic_file_cleanup()','EXECUTE'),'service has narrow preparation RPC');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_abandoned_draft_discovery.delete_was_dispatched(uuid)','EXECUTE'),'no private retry-helper access');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_file_retention.control','UPDATE'),'service cannot change deletion controls');
SELECT ok((SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog','statement_timeout=5s','lock_timeout=1s']
 FROM pg_proc WHERE oid='public.prepare_automatic_file_cleanup()'::regprocedure),'bounded dedicated-owner preparation');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok('SELECT pg_temp.cleaner273_prepare()','42501','Cleanup service required','customer context cannot invoke owner RPC');
SELECT ok(NOT pg_temp.cleaner273_dispatched('00000000-0000-4000-8000-000000273099'),'unknown lineage has no fabricated dispatch');
-- Synthetic lineage only; no Storage row or cleanup controls are needed.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000273001','Synthetic cleaner 273','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000273010','authenticated','authenticated','cleaner273@example.invalid','','{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000273010','Synthetic cleaner owner','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
 VALUES('00000000-0000-4000-8000-000000273020','00000000-0000-4000-8000-000000273001',
 '00000000-0000-4000-8000-000000273010','bw_print','registered','draft',clock_timestamp());
SET LOCAL ROLE swiftpress_function_owner;
INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES('00000000-0000-4000-8000-000000273030','00000000-0000-4000-8000-000000273020',now(),
 '{"path":"synthetic273","objects":[],"resource_kind":"orphan_original"}',repeat('a',64),'orphan_original',true,'review','eventual_retry_pending');
INSERT INTO swiftpress_abandoned_drafts.executions(id,state,lease_until,ended_at)
 VALUES('00000000-0000-4000-8000-000000273040','done',clock_timestamp()+interval '2 minutes',clock_timestamp());
INSERT INTO swiftpress_abandoned_draft_discovery.retry_attempts(execution_id,claim_id,attempt_id,generation,manifest,manifest_digest,probe_only,dispatch_before)
 VALUES('00000000-0000-4000-8000-000000273040','00000000-0000-4000-8000-000000273050',
 '00000000-0000-4000-8000-000000273030',1,'{"path":"synthetic273"}',repeat('b',64),false,clock_timestamp()+interval '30 seconds');
RESET ROLE;
SELECT ok(NOT pg_temp.cleaner273_dispatched('00000000-0000-4000-8000-000000273030'),'claim without dispatch has not consumed DELETE');
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET checked_at=clock_timestamp(),dispatched_at=clock_timestamp()
 WHERE execution_id='00000000-0000-4000-8000-000000273040';
RESET ROLE;
SELECT ok(pg_temp.cleaner273_dispatched('00000000-0000-4000-8000-000000273030'),'crash after dispatch consumes DELETE even without outcome');
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET finished_at=clock_timestamp(),outcome='uncertain',evidence='{"physical_erasure":false}'
 WHERE execution_id='00000000-0000-4000-8000-000000273040';
RESET ROLE;
SELECT ok(pg_temp.cleaner273_dispatched('00000000-0000-4000-8000-000000273030'),'recorded ambiguous response still consumes DELETE');
SELECT throws_ok('SELECT pg_temp.cleaner273_clear_dispatch()','55000',NULL,'consumed dispatch cannot be cleared');
SELECT throws_ok('SELECT pg_temp.cleaner273_delete_attempt()','55000',NULL,'attempt history cannot be deleted');
SELECT ok(NOT has_function_privilege('anon','swiftpress_abandoned_draft_discovery.delete_was_dispatched(uuid)','EXECUTE'),'anonymous cannot access dispatch evidence');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='swiftpress_file_retention.objects'::regclass),'retention objects retain FORCE RLS');
SELECT throws_ok('SELECT pg_temp.cleaner273_tamper_manifest()','55000',NULL,'queue manifest cannot be rewritten');
SELECT is(pg_temp.cleaner273_outcome(),'uncertain','original uncertainty survives all rejected changes');
SELECT * FROM finish();
ROLLBACK;
