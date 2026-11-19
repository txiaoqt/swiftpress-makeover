-- Rollback-only regression for read-scan reuse; no writer or provider qualification.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(10);
SELECT ok((SELECT l.lanname='plpgsql' AND p.prosecdef AND p.provolatile='s'
 AND p.proowner='swiftpress_function_owner'::regrole
 AND p.proconfig=ARRAY['search_path=pg_catalog']
 FROM pg_proc p JOIN pg_language l ON l.oid=p.prolang
 WHERE p.oid='public.get_registered_customer_upload_context(uuid)'::regprocedure),
 'context retains its owner, stable security-definer mode and fixed search path');
SELECT ok(has_function_privilege('authenticated','public.get_registered_customer_upload_context(uuid)','EXECUTE')
 AND NOT has_function_privilege('anon','public.get_registered_customer_upload_context(uuid)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.get_registered_customer_upload_context(uuid)','EXECUTE'),
 'only the original customer RPC execution grant remains');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE')
 AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
 AND member='postgres'::regrole AND grantor='postgres'::regrole), 'installer authority is removed');
SELECT ok((SELECT prosrc LIKE '%INTO v_file_count,v_files,v_pending_removals,v_max_file_sequence%'
 AND prosrc LIKE '%max(w.logical_file_sequence)%'
 AND prosrc LIKE '%v_customer_id :=%public.current_profile_id()%'
 FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure),
 'one RLS-filtered scan supplies metadata while retained attempt allocation and actor checks remain');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),
 ARRAY['search_path=pg_catalog','statement_timeout=5s'], 'Guest admission deadline remains five seconds');
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_abandoned_drafts','USAGE')
 AND NOT has_schema_privilege('anon','swiftpress_abandoned_drafts','USAGE')
 AND NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),
 'external roles receive no private metadata schema access');
SELECT ok(NOT has_function_privilege('authenticated','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('anon','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE'),
 'external callers cannot invoke the removal core with invented actor context');
SELECT ok(NOT has_function_privilege('authenticated','public.guard_private_photo_removal_update()','EXECUTE')
 AND NOT has_function_privilege('service_role','public.guard_private_photo_removal_update()','EXECUTE'),
 'private invalidation authority is not an externally callable mutation');
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000000001')$$,
 '42501',NULL::text,'anonymous context access is rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims','{}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000000001')$$,
 '42501',NULL::text,'missing actor cannot read metadata through the protected owner');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
