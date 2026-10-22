-- NEW isolated qualification: no Guest fixtures, no Storage writes or invented
-- acceptance receipts. Predicate vectors are NOT accepted production attempts.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
  OR to_regprocedure('swiftpress_abandoned_drafts.assert_storage_receipt(uuid)') IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit isolated receipt/readiness test context required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(34);
CREATE TEMP TABLE cp239_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp239_storage ON COMMIT DROP AS SELECT count(*) AS n FROM storage.objects;
-- Registered-only fixtures: one branch (37 inventory rows), one auth user/profile,
-- one submission/session, diagnostic queue/head. No attempts, files or payments.
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('bfb059f0-5901-4112-9979-76c4d7220226','CP239 rollback branch','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('b59b61bc-0736-40c4-8246-d73fd1a71d27','authenticated','authenticated','cp239@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('b59b61bc-0736-40c4-8246-d73fd1a71d27','CP239 synthetic','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('552f5098-d39f-4511-b5d6-b9ffea157fde','bfb059f0-5901-4112-9979-76c4d7220226','b59b61bc-0736-40c4-8246-d73fd1a71d27','bw_print','registered','draft');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE n name; BEGIN
 SELECT nspname INTO STRICT n FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',n);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp239_probe(p_case text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b text:='order-files'; p text:='registered/predicate/vector/1/identity';
 id uuid:='e3816c98-5198-4ed9-a8d4-1ac0ae659def'; v text:='test-version';
 ab text:='order-files'; ap text:='registered/predicate/vector/1/identity';
 aid uuid:='e3816c98-5198-4ed9-a8d4-1ac0ae659def'; av text:='test-version';
BEGIN
 IF p_case='version' THEN av:='different-version';
 ELSIF p_case='id' THEN aid:='94f28c46-1b11-4a1c-9d21-1ba14773abb3';
 ELSIF p_case='bucket' THEN ab:='unrelated';
 ELSIF p_case='path' THEN ap:=ap||'/substitution';
 ELSIF p_case='no_id' THEN aid:=NULL;
 ELSIF p_case='no_version' THEN av:=NULL;
 ELSIF p_case='no_receipt_version' THEN v:=NULL;
 ELSIF p_case='empty_version' THEN av:='';
 ELSIF p_case='unknown_receipt' THEN
  PERFORM swiftpress_abandoned_drafts.assert_storage_receipt('94f28c46-1b11-4a1c-9d21-1ba14773abb3'); RETURN false;
 ELSIF p_case='seed' THEN
  INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,state,resource_kind)
  VALUES('a5fa458d-9e53-4fab-b126-30bb0d003ba9','552f5098-d39f-4511-b5d6-b9ffea157fde',statement_timestamp(),
   '{"objects":[{"bucket":"order-files","path":"diagnostic-only","object_id":null,"storage_version":null}]}'::jsonb,
   encode(sha256(convert_to('{"objects":[{"bucket":"order-files","path":"diagnostic-only","object_id":null,"storage_version":null}]}'::jsonb::text,'UTF8')),'hex'),'review','file');
  INSERT INTO swiftpress_abandoned_drafts.reconciliation(file_id,ordinal,next_check_at)
   VALUES('a5fa458d-9e53-4fab-b126-30bb0d003ba9',1,statement_timestamp()-interval '1 second'); RETURN true;
 ELSIF p_case='discovery_defer' THEN UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET next_start_at=statement_timestamp()+interval '1 day'; RETURN true;
 ELSIF p_case='discovery_due' THEN UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET next_start_at=statement_timestamp()-interval '1 second'; RETURN true;
 ELSIF p_case='on' THEN UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,schedule_enabled=true; RETURN true;
 ELSIF p_case='off' THEN UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=false,schedule_enabled=false; RETURN true;
 ELSIF p_case='lifecycle_only' THEN UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,schedule_enabled=false; RETURN true;
 ELSIF p_case='schedule_only' THEN UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=false,schedule_enabled=true; RETURN true;
 ELSIF p_case='not_due' THEN UPDATE swiftpress_abandoned_drafts.reconciliation SET next_check_at=statement_timestamp()+interval '1 hour'; RETURN true;
 ELSIF p_case='due' THEN UPDATE swiftpress_abandoned_drafts.reconciliation SET next_check_at=statement_timestamp()-interval '1 second'; RETURN true;
 ELSIF p_case='review' THEN UPDATE swiftpress_abandoned_drafts.reconciliation SET review_reason='identity_mismatch'; RETURN true;
 ELSIF p_case='legacy' THEN UPDATE swiftpress_abandoned_drafts.sessions SET automatic_armed=true,disconnect_after=statement_timestamp()-interval '1 second'; RETURN true;
 ELSIF p_case='gates' THEN RETURN NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR schedule_enabled
  OR eligibility_enabled OR deletion_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted);
 ELSIF p_case<>'same' THEN RAISE EXCEPTION 'Unknown test case'; END IF;
 RETURN swiftpress_abandoned_drafts.storage_receipt_matches(b,p,id,v,ab,ap,aid,av);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp239_probe(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp239_probe(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
-- 1-10: actual SQL predicate and missing-receipt rejection, not positive adoption.
SELECT is(pg_temp.cp239_probe('same'),true,'matching exact receipt tuple');
SELECT is(pg_temp.cp239_probe('version'),false,'same ID changed version rejected');
SELECT is(pg_temp.cp239_probe('id'),false,'substituted ID rejected');
SELECT is(pg_temp.cp239_probe('bucket'),false,'wrong bucket rejected');
SELECT is(pg_temp.cp239_probe('path'),false,'wrong path rejected');
SELECT is(pg_temp.cp239_probe('no_id'),false,'missing current object rejected');
SELECT is(pg_temp.cp239_probe('no_version'),false,'missing current version rejected');
SELECT is(pg_temp.cp239_probe('no_receipt_version'),false,'missing receipt version rejected');
SELECT is(pg_temp.cp239_probe('empty_version'),false,'blank version rejected');
SELECT throws_ok($$SELECT pg_temp.cp239_probe('unknown_receipt')$$,'55000','Exact managed Storage receipt unavailable','no fabricated receipt fallback');
-- 11-16: helper remains private; public readiness preserves existing grants.
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_abandoned_drafts.assert_storage_receipt(uuid)','EXECUTE'),'customer cannot call receipt helper');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_abandoned_drafts.assert_storage_receipt(uuid)','EXECUTE'),'service has no direct receipt helper');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'no direct private schema exposure');
SELECT ok((SELECT prosecdef AND proowner='swiftpress_function_owner'::regrole AND 'search_path=pg_catalog'=ANY(proconfig)
 FROM pg_proc WHERE oid='public.abandoned_draft_schedule_ready()'::regprocedure),'readiness restricted definer');
SELECT ok(NOT has_function_privilege('anon','public.abandoned_draft_schedule_ready()','EXECUTE'),'anonymous readiness denied');
SELECT ok(NOT has_function_privilege('authenticated','public.abandoned_draft_schedule_ready()','EXECUTE'),'customer readiness denied');
-- 17-23: due observations alone, both gates, review/backoff and legacy behavior.
-- Isolate reconciliation readiness from the later additive daily scan.
SELECT pg_temp.cp239_probe('discovery_defer');
SELECT pg_temp.cp239_probe('on');
SELECT is(public.abandoned_draft_schedule_ready(),false,'no work means not ready');
SELECT pg_temp.cp239_probe('seed');
SELECT is(public.abandoned_draft_schedule_ready(),true,'due reconciliation alone schedules');
SELECT pg_temp.cp239_probe('lifecycle_only');
SELECT is(public.abandoned_draft_schedule_ready(),false,'disabled schedule blocks');
SELECT pg_temp.cp239_probe('schedule_only');
SELECT is(public.abandoned_draft_schedule_ready(),false,'disabled lifecycle blocks');
SELECT pg_temp.cp239_probe('on'); SELECT pg_temp.cp239_probe('not_due');
SELECT is(public.abandoned_draft_schedule_ready(),false,'backoff prevents unnecessary invocation');
SELECT pg_temp.cp239_probe('due'); SELECT pg_temp.cp239_probe('review');
SELECT is(public.abandoned_draft_schedule_ready(),false,'manual review is not automatic work');
SELECT pg_temp.cp239_probe('discovery_due');
SELECT is(public.abandoned_draft_schedule_ready(),true,'due daily discovery independently schedules maintenance');
SELECT pg_temp.cp239_probe('discovery_defer');
SELECT pg_temp.cp239_probe('legacy');
SELECT is(public.abandoned_draft_schedule_ready(),true,'legacy session readiness preserved');
-- 24-33: index, deferred guard, RLS and complete rollback/security boundaries.
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='swiftpress_abandoned_drafts' AND indexname='cp03a_reconciliation_due'),'indexed readiness');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.order_files'::regclass AND tgname='cp03a_receipt_at_transaction_end' AND tgdeferrable AND tginitdeferred),'deferred adoption recheck installed');
SELECT ok((SELECT bool_and(relrowsecurity AND relforcerowsecurity AND relowner='swiftpress_function_owner'::regrole)
 FROM pg_class WHERE relnamespace='swiftpress_abandoned_drafts'::regnamespace AND relkind='r'),'private ownership and FORCE RLS preserved');
SELECT pg_temp.cp239_probe('off');
SELECT is(pg_temp.cp239_probe('gates'),true,'all seven gates false');
SELECT is((SELECT count(*) FROM storage.objects),(SELECT n FROM cp239_storage),'no Storage catalog mutation');
SELECT is((SELECT count(*) FROM ((SELECT * FROM cp239_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)
 UNION ALL (SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp239_members)) d),0::bigint,'memberships restored');
SELECT is((SELECT count(*) FROM public.branch_inventory WHERE branch_id='bfb059f0-5901-4112-9979-76c4d7220226'),37::bigint,'inventory side effects accounted');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'public table contract preserved');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='swiftpress_abandoned_drafts'::regnamespace AND relkind='r'),10::bigint,'exact complete private extension count');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_abandoned_drafts.coordinator','UPDATE'),'no gate mutation authority');
SELECT * FROM finish();
ROLLBACK;
