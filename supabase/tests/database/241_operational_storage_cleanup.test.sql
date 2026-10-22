-- Negative authority/protocol tests, not fabricated provider acceptance.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'cp03a_deletion'
  OR current_setting('server_version') NOT LIKE '17.6%'
  OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable operational test context required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
CREATE TEMP TABLE cp241_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE cp241_storage ON COMMIT DROP AS SELECT md5(coalesce(jsonb_agg(to_jsonb(o) ORDER BY id)::text,'[]')) AS digest FROM storage.objects o;
SELECT plan(37);
SELECT ok((SELECT p.proowner='swiftpress_function_owner'::regrole FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): dedicated owner');
SELECT ok((SELECT p.prosecdef FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): security definer');
SELECT ok((SELECT 'search_path=pg_catalog'=ANY(p.proconfig) FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): fixed search path');
SELECT ok((SELECT has_function_privilege('service_role',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): service execute');
SELECT ok((SELECT NOT has_function_privilege('anon',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): no anonymous execute');
SELECT ok((SELECT NOT has_function_privilege('authenticated',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.claim_abandoned_operational_cleanup()'::regprocedure),'claim_abandoned_operational_cleanup(): no authenticated execute');
SELECT ok((SELECT p.proowner='swiftpress_function_owner'::regrole FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): dedicated owner');
SELECT ok((SELECT p.prosecdef FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): security definer');
SELECT ok((SELECT 'search_path=pg_catalog'=ANY(p.proconfig) FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): fixed search path');
SELECT ok((SELECT has_function_privilege('service_role',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): service execute');
SELECT ok((SELECT NOT has_function_privilege('anon',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): no anonymous execute');
SELECT ok((SELECT NOT has_function_privilege('authenticated',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure),'recheck_abandoned_operational_cleanup(uuid,uuid): no authenticated execute');
SELECT ok((SELECT p.proowner='swiftpress_function_owner'::regrole FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): dedicated owner');
SELECT ok((SELECT p.prosecdef FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): security definer');
SELECT ok((SELECT 'search_path=pg_catalog'=ANY(p.proconfig) FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): fixed search path');
SELECT ok((SELECT has_function_privilege('service_role',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): service execute');
SELECT ok((SELECT NOT has_function_privilege('anon',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): no anonymous execute');
SELECT ok((SELECT NOT has_function_privilege('authenticated',p.oid,'EXECUTE') FROM pg_proc p WHERE p.oid='public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure),'finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb): no authenticated execute');
SELECT ok(NOT has_function_privilege('service_role','public.claim_abandoned_eventual_cleanup()','EXECUTE'),'old path-only caller fenced: claim_abandoned_eventual_cleanup()');
SELECT ok(NOT has_function_privilege('service_role','public.recheck_abandoned_eventual_cleanup(uuid,uuid)','EXECUTE'),'old path-only caller fenced: recheck_abandoned_eventual_cleanup(uuid,uuid)');
SELECT ok(NOT has_function_privilege('service_role','public.observe_abandoned_eventual_cleanup(uuid,uuid,text)','EXECUTE'),'old path-only caller fenced: observe_abandoned_eventual_cleanup(uuid,uuid,text)');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity AND relowner='swiftpress_function_owner'::regrole FROM pg_class WHERE oid='swiftpress_abandoned_draft_discovery.operational_results'::regclass),'operational history restricted owner and FORCE RLS');
SELECT ok(NOT has_table_privilege('anon','swiftpress_abandoned_draft_discovery.operational_results','SELECT,INSERT,UPDATE,DELETE'),'no direct anon operational history privileges');
SELECT ok(NOT has_table_privilege('authenticated','swiftpress_abandoned_draft_discovery.operational_results','SELECT,INSERT,UPDATE,DELETE'),'no direct authenticated operational history privileges');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_abandoned_draft_discovery.operational_results','SELECT,INSERT,UPDATE,DELETE'),'no direct service_role operational history privileges');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted),'all seven gates remain false');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE'),'installer public CREATE restored');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.claim_abandoned_operational_cleanup(),NULL::jsonb,'disabled coordinator cannot admit work');
SELECT is(public.recheck_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111'),false,'unowned claim cannot recheck');
SELECT throws_ok($$SELECT public.finish_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','acknowledged','{"protocol": 1, "provider_version": "1.80.2", "response": null, "absent": false, "absence_response": null, "physical_erasure": false}'::jsonb)$$,'22023','Invalid operational evidence','reject malformed protocol, provider, finality or absence');
SELECT throws_ok($$SELECT public.finish_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','acknowledged','{"protocol": 2, "provider_version": "1.70.3", "response": null, "absent": false, "absence_response": null, "physical_erasure": false}'::jsonb)$$,'22023','Invalid operational evidence','reject malformed protocol, provider, finality or absence');
SELECT throws_ok($$SELECT public.finish_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','acknowledged','{"protocol": 2, "provider_version": "1.80.2", "response": null, "absent": false, "absence_response": null, "physical_erasure": true}'::jsonb)$$,'22023','Invalid operational evidence','reject malformed protocol, provider, finality or absence');
SELECT throws_ok($$SELECT public.finish_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','acknowledged','{"protocol": 2, "provider_version": "1.80.2", "response": null, "absent": null, "absence_response": null, "physical_erasure": false}'::jsonb)$$,'22023','Invalid operational evidence','reject malformed protocol, provider, finality or absence');
SELECT is(public.finish_abandoned_operational_cleanup('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111111','uncertain','{"protocol": 2, "provider_version": "1.80.2", "response": null, "absent": false, "absence_response": null, "physical_erasure": false}'::jsonb),'{"recorded":false,"completed":false}'::jsonb,'fabricated claim cannot record or finalize');
RESET ROLE;
SELECT is((SELECT count(*) FROM swiftpress_abandoned_draft_discovery.operational_results),0::bigint,'no fabricated operational completion stored');
SELECT is((SELECT md5(coalesce(jsonb_agg(to_jsonb(o) ORDER BY id)::text,'[]')) FROM storage.objects o),(SELECT digest FROM cp241_storage),'Storage catalog unchanged');
SELECT ok(NOT EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM cp241_members) UNION ALL (SELECT * FROM cp241_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)),'owner memberships unchanged');
SELECT * FROM finish();
ROLLBACK;
