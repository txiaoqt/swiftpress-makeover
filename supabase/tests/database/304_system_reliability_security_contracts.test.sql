-- Disposable verification; no external calls or business-row mutation.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(14);
SELECT has_function('public','get_manual_file_analysis_state',ARRAY['uuid'],'Manual reconciliation contract exists');
SELECT ok((SELECT prosecdef AND provolatile='s' AND proowner='swiftpress_file_analysis_owner'::regrole AND 'search_path=pg_catalog'=ANY(proconfig)
 FROM pg_proc WHERE oid='public.get_manual_file_analysis_state(uuid)'::regprocedure),'Manual read keeps dedicated ownership and fixed search path');
SELECT ok(NOT has_function_privilege('anon','public.get_manual_file_analysis_state(uuid)','EXECUTE'),'Anon cannot read Manual state');
SELECT ok(NOT has_function_privilege('authenticated','public.get_manual_file_analysis_state(uuid)','EXECUTE'),'Browsers cannot read service-only state');
SELECT ok(has_function_privilege('service_role','public.get_manual_file_analysis_state(uuid)','EXECUTE'),'Service authority can reconcile Manual completion');
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.get_manual_file_analysis_state('00000000-0000-4000-8000-000000304001')$q$,'42501',NULL,'Browser execution denied');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($q$SELECT public.get_manual_file_analysis_state(NULL)$q$,'22004',NULL,'Service rejects missing identity');
SELECT throws_ok($q$SELECT public.get_manual_file_analysis_state('00000000-0000-4000-8000-000000304001')$q$,'P0002',NULL,'Service does not invent nonexistent state');
RESET ROLE;
SELECT is((SELECT count(*)::integer FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_reliability_rls_%'),27,'27 configuration policy boundaries installed');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_reliability_rls_%'
 AND (prosecdef OR provolatile<>'s' OR NOT ('search_path=pg_catalog'=ANY(proconfig)) OR proowner<>'swiftpress_function_owner'::regrole)),
 'Planning boundaries retain caller authority and statement snapshots');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_reliability_rls_%'
 AND (has_function_privilege('anon',oid,'EXECUTE') OR has_function_privilege('authenticated',oid,'EXECUTE'))),'Browsers cannot call policy helpers');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.services s JOIN storage.buckets b ON b.id='order-files' WHERE b.file_size_limit IS NOT NULL AND s.maximum_file_size_bytes>b.file_size_limit),'Advertised limits fit private bucket');
SELECT is((SELECT count(*)::integer FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43,'43 public application tables preserved');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.swiftpress_reliability_rls_19688d7f5a7f(public.order_submissions)','EXECUTE'),'Existing protected reporting views can evaluate the shared submission predicate');
SELECT * FROM finish();
ROLLBACK;
