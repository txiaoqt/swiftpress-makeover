-- CP03A preparation only. These assertions do not establish byte-write finality
-- or physical deletion acceptance. Run only after privilege review, in isolation.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(38);

-- 1-12: catalog/security checks need no temporary owner-role membership.
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'application table contract unchanged');
-- Exact inventory, not a relaxed count: preserve the original seven-table
-- baseline and permit only the complete, explicitly named additive extension.
-- Missing extension tables or unexpected/partial installations still fail.
SELECT is(ARRAY(SELECT c.relname::text FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r' ORDER BY c.relname),
 ARRAY(SELECT name FROM (VALUES ('cleanup_queue',false),('coordinator',false),('executions',false),
  ('participants',false),('sessions',false),('slots',false),('writes',false),
  ('reconciliation',true),('reconciliation_cursor',true),('reconciliation_observations',true)) expected(name,extension)
 WHERE NOT extension OR to_regprocedure('public.observe_abandoned_draft_reconciliation(integer)') IS NOT NULL
 ORDER BY name),'exact baseline or complete reconciliation ledgers remain private');
SELECT ok((SELECT bool_and(c.relrowsecurity AND c.relforcerowsecurity) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r'),'all private tables force RLS');
SELECT ok((SELECT bool_and(pg_get_userbyid(c.relowner)='swiftpress_function_owner') FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r'),'existing restricted owner owns ledgers');
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_abandoned_drafts','USAGE'),'customers cannot enter private schema');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'service has RPC-only private access');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE'),'temporary CREATE removed');
SELECT ok(NOT has_function_privilege('authenticated','public.claim_abandoned_draft_file_cleanup(integer,integer,integer)','EXECUTE'),'customers cannot claim cleanup');
SELECT ok(has_function_privilege('service_role','public.claim_abandoned_draft_file_cleanup(integer,integer,integer)','EXECUTE'),'service can invoke fail-closed claim contract');
SELECT ok(has_function_privilege('authenticated','public.registered_draft_participation(uuid,uuid,uuid,text)','EXECUTE'),'customer participation is granted');
SELECT ok(NOT has_function_privilege('anon','public.cancel_registered_customer_drafts_for_logout(integer)','EXECUTE'),'anonymous logout cancellation denied');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='swiftpress_abandoned_drafts' AND indexname='cp03a_session_deadlines' AND indexdef LIKE '%abandoned_at IS NULL%'),'deadline discovery has a partial index');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
-- 13-20: real RPC results, including arbitrary execution rejection.
SELECT is(public.coordinate_abandoned_draft_cleanup(10,10),'{"protocol":1,"ready":false}'::jsonb,'coordinator cannot dispatch unproven writes');
SELECT throws_ok($$SELECT public.coordinate_abandoned_draft_cleanup(11,10)$$,'22023','Invalid coordinator bounds','session batch is bounded');
SELECT throws_ok($$SELECT public.claim_abandoned_draft_file_cleanup(10,21,3)$$,'22023','Invalid cleanup bounds','object batch is bounded');
SELECT throws_ok($$SELECT public.claim_abandoned_draft_file_cleanup(10,20,4)$$,'22023','Invalid cleanup bounds','automatic attempts are bounded');
SELECT throws_ok($$SELECT public.claim_abandoned_draft_file_cleanup(10,20,3)$$,'55000','CP03A blocked: Storage write finality not proven','claim cannot manufacture a fence');
SELECT throws_ok($$SELECT public.recheck_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000233999')$$,'55000','CP03A blocked: no authorized cleanup execution','arbitrary execution cannot recheck');
SELECT throws_ok($$SELECT public.finalize_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000233999')$$,'55000','CP03A blocked: physical absence and writer fence unproven','metadata absence cannot finalize');
SELECT throws_ok($$SELECT public.retry_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000233999')$$,'55000','CP03A blocked: no authorized cleanup execution','retry cannot invent an execution');
RESET ROLE;

INSERT INTO public.branches(id,name,address,is_active)
 VALUES('00000000-0000-4000-8000-000000233001','CP03A synthetic branch','Rollback-only fixture',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000233010','authenticated','authenticated','cp03a-233@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000233010','CP03A synthetic customer','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233001','00000000-0000-4000-8000-000000233010','bw_print','registered','draft'),
 ('00000000-0000-4000-8000-000000233102','00000000-0000-4000-8000-000000233001','00000000-0000-4000-8000-000000233010','colored_print','registered','draft');
CREATE TEMP TABLE cp233_tokens(participant uuid PRIMARY KEY,token jsonb);
GRANT SELECT,INSERT ON cp233_tokens TO authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000233010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO cp233_tokens VALUES('00000000-0000-4000-8000-000000233201',
 public.registered_draft_participation('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233201',NULL,'join')),
 ('00000000-0000-4000-8000-000000233202',
 public.registered_draft_participation('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233202',NULL,'join'));
-- 21-32: ownership, idempotency and participation exercise production guards.
SELECT ok((SELECT bool_and((token->>'protocol')::integer=1 AND (token->>'generation')::uuid IS NOT NULL) FROM cp233_tokens),'each tab receives a server generation');
SELECT is(public.registered_draft_participation('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233201',NULL,'join'),(SELECT token FROM cp233_tokens WHERE participant='00000000-0000-4000-8000-000000233201'),'join retry is idempotent');
SELECT throws_ok($$SELECT public.registered_draft_participation('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233201','00000000-0000-4000-8000-000000233999','renew')$$,'PT409','Stale participation','stale generation rejected');
SELECT is(public.registered_draft_participation('00000000-0000-4000-8000-000000233101',participant,(token->>'generation')::uuid,'close'),token,'close is a hint, not cancellation') FROM cp233_tokens WHERE participant='00000000-0000-4000-8000-000000233201';
SELECT is(public.registered_draft_participation('00000000-0000-4000-8000-000000233101',participant,(token->>'generation')::uuid,'renew'),token,'other legitimate tab remains active') FROM cp233_tokens WHERE participant='00000000-0000-4000-8000-000000233202';
SELECT is(public.cancel_registered_draft_for_exit('00000000-0000-4000-8000-000000233101'),'accepted','LEAVE closes an eligible draft');
SELECT is(public.cancel_registered_draft_for_exit('00000000-0000-4000-8000-000000233101'),'already_canceled','LEAVE retry is idempotent');
SELECT throws_ok($$SELECT public.registered_draft_participation('00000000-0000-4000-8000-000000233101','00000000-0000-4000-8000-000000233203',NULL,'join')$$,'55000','Draft participation unavailable','closed draft cannot resume');
SELECT throws_ok($$SELECT public.admit_registered_draft_write('00000000-0000-4000-8000-000000233101','registered/00000000-0000-4000-8000-000000233010/00000000-0000-4000-8000-000000233101/1')$$,'55000','Write admission closed','late write admission denied');
SELECT is(public.cancel_registered_customer_drafts_for_logout(10)->>'accepted','1','logout discovers draft without a hidden submission id');
SELECT is(public.cancel_registered_customer_drafts_for_logout(10)->>'accepted','0','logout retry does not cancel twice');
SELECT throws_ok($$SELECT public.cancel_registered_customer_drafts_for_logout(11)$$,'22023','Invalid logout batch','logout discovery is bounded');
RESET ROLE;
-- Preparation boundaries: these catalog assertions supplement the functional
-- activation/creation/removal cases in Test 234. They do not activate anything.
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.order_submissions'::regclass
 AND tgname='cp03a_registered_session_creation' AND NOT tgisinternal),'legacy creation INSERT has atomic session initialization');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef
 AND 'search_path=pg_catalog'=ANY(proconfig) FROM pg_proc
 WHERE oid='public.cp03a_initialize_registered_session()'::regprocedure),'initialization trigger has restricted ownership and fixed path');
SELECT ok(NOT has_function_privilege('authenticated','public.cp03a_initialize_registered_session()','EXECUTE'),'customers cannot invoke trigger authority directly');
SELECT is((SELECT count(*) FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relname='coordinator'
 AND a.attname IN ('lifecycle_enabled','eligibility_enabled','deletion_enabled','schedule_enabled') AND a.attnotnull),4::bigint,'four distinct nonnull activation boundaries');
SELECT ok(NOT has_table_privilege('authenticated',(SELECT c.oid FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relname='coordinator'),'UPDATE'),'customers cannot activate coordination');
SELECT ok(NOT has_table_privilege('service_role',(SELECT c.oid FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relname='coordinator'),'UPDATE'),'service execution does not grant activation authority');
SELECT * FROM finish();
ROLLBACK;
