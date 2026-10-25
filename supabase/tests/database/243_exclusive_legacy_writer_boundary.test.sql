-- Disposable isolated PostgreSQL only. Storage rows below are synthetic metadata
-- doubles, NOT provider uploads/receipts or physical writer-finality evidence.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable test opt-in required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(45);
CREATE TEMP TABLE cp243_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE s name; BEGIN
 SELECT nspname INTO STRICT s FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',s);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp243_probe(action text,attempt uuid DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v jsonb;
BEGIN
 IF action='enable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true WHERE singleton;
 ELSIF action='disable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET writer_boundary_enabled=false,identity_mapping_ready=false,lifecycle_enabled=false WHERE singleton;
 ELSIF action='config' THEN SELECT to_jsonb(c) INTO v FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;
 ELSIF action='attempt' THEN SELECT to_jsonb(w) INTO v FROM swiftpress_abandoned_drafts.writes w WHERE attempt_id=attempt
  AND submission_id IN ('00000000-0000-4000-8000-000000243101','00000000-0000-4000-8000-000000243201');
 ELSIF action='rotate' THEN UPDATE swiftpress_abandoned_drafts.slots SET generation=gen_random_uuid()
  WHERE submission_id='00000000-0000-4000-8000-000000243101' AND file_sequence=2;
 ELSE RAISE EXCEPTION 'Unknown isolated action'; END IF;
 RETURN coalesce(v,'{}'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp243_probe(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp243_probe(text,uuid) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
-- Invoker helper accepts either RLS zero rows or permission denial, never writes.
CREATE FUNCTION pg_temp.cp243_legacy_update_denied() RETURNS boolean LANGUAGE plpgsql AS $f$
DECLARE n integer;
BEGIN
 UPDATE storage.objects SET metadata=metadata WHERE bucket_id='order-files'
  AND name='registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243102/1';
 GET DIAGNOSTICS n=ROW_COUNT; RETURN n=0;
EXCEPTION WHEN insufficient_privilege THEN RETURN true;
END $f$;
CREATE TEMP TABLE cp243_tickets(label text PRIMARY KEY,value jsonb);
CREATE TEMP TABLE cp243_claims(label text PRIMARY KEY,value jsonb);
GRANT SELECT,INSERT ON cp243_tickets,cp243_claims TO authenticated,service_role;
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000243001','CP243 isolated','Synthetic',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,
 '{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
 WHERE id='00000000-0000-4000-8000-000000243001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000243010','authenticated','authenticated','cp243@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000243010','CP243 synthetic','customer',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,created_at,submission_expires_at)
 VALUES('00000000-0000-4000-8000-000000243020','00000000-0000-4000-8000-000000243001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf')),now()-interval '1 minute',now()+interval '29 minutes');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status) VALUES
 ('00000000-0000-4000-8000-000000243101','00000000-0000-4000-8000-000000243001','00000000-0000-4000-8000-000000243010','bw_print','registered','draft'),
 ('00000000-0000-4000-8000-000000243102','00000000-0000-4000-8000-000000243001','00000000-0000-4000-8000-000000243010','bw_print','registered','draft');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at) VALUES
 ('00000000-0000-4000-8000-000000243201','00000000-0000-4000-8000-000000243001','00000000-0000-4000-8000-000000243020','bw_print','walk_in','draft',now()+interval '29 minutes'),
 ('00000000-0000-4000-8000-000000243202','00000000-0000-4000-8000-000000243001','00000000-0000-4000-8000-000000243020','bw_print','walk_in','draft',now()+interval '29 minutes');
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT DO NOTHING;
-- Adversarial fixture policies model a pre-existing permissive QA prefix and
-- a permissive UPDATE policy. They exist only in this rollback transaction;
-- production migration adds no permissive policy or table privilege.
CREATE POLICY cp243_qa_legacy_prefix ON storage.objects FOR INSERT TO anon
 WITH CHECK(bucket_id='order-files' AND name LIKE 'registered/00000000-0000-4000-8000-000000243010/%');
CREATE POLICY cp243_update_fixture ON storage.objects FOR UPDATE TO authenticated
 USING(bucket_id='order-files' AND (name LIKE 'registered/00000000-0000-4000-8000-000000243010/%' OR name='cp243-fixture/source'))
 WITH CHECK(bucket_id='order-files' AND (name LIKE 'registered/00000000-0000-4000-8000-000000243010/%' OR name='cp243-fixture/source'));
CREATE POLICY cp243_read_fixture ON storage.objects FOR SELECT TO authenticated
 USING(bucket_id='order-files' AND (name LIKE 'registered/00000000-0000-4000-8000-000000243010/%' OR name='cp243-fixture/source'));
INSERT INTO storage.objects(bucket_id,name) VALUES('order-files','cp243-fixture/source');
SET LOCAL ROLE anon;
SELECT is(public.cp03a_legacy_storage_writes_allowed(),true,'disabled policy gate defers to existing authorization');
SELECT lives_ok($$INSERT INTO storage.objects(bucket_id,name) VALUES('order-files','registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/9')$$,'disabled pre-existing anonymous QA prefix behavior preserved');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000243010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.can_stage_registered_customer_storage_object('registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/1'),true,'disabled mode retains valid staging predicate');
SELECT lives_ok($$INSERT INTO storage.objects(bucket_id,name,owner_id,metadata,version) VALUES('order-files','registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243102/1','00000000-0000-4000-8000-000000243010','{"size":7,"mimetype":"application/pdf"}','mock-legacy-reg')$$,'disabled mode actual browser-role Storage RLS INSERT allowed');
SELECT lives_ok($$SELECT public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243102/1','synthetic.pdf')$$,'disabled mode legacy Registered registration retained');
SELECT is(pg_temp.cp243_legacy_update_denied(),false,'disabled restrictive UPDATE fence preserves permissive fixture authorization');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name,metadata,version) VALUES('order-files','walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243202/1','{"size":7,"mimetype":"application/pdf"}','mock-legacy-guest');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.register_guest_staged_file('00000000-0000-4000-8000-000000243020',repeat('a',64),'walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243202/1','synthetic.pdf')$$,'disabled Guest legacy registration retained');
RESET ROLE;
SELECT pg_temp.cp243_probe('enable');
SET LOCAL ROLE anon;
SELECT is(public.cp03a_legacy_storage_writes_allowed(),false,'enabled policy gate denies legacy namespace');
SELECT throws_ok($$INSERT INTO storage.objects(bucket_id,name) VALUES('order-files','registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/8')$$,'42501',NULL,'restrictive fence defeats another permissive anonymous QA INSERT policy');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000243010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.can_stage_registered_customer_storage_object('registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/1'),false,'database gate denies same legacy path independent of stale app flags');
SELECT throws_ok($$INSERT INTO storage.objects(bucket_id,name,owner_id) VALUES('order-files','registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/1','00000000-0000-4000-8000-000000243010')$$,'42501',NULL,'enabled actual browser-role Storage INSERT denied');
SELECT ok(pg_temp.cp243_legacy_update_denied(),'browser cannot UPDATE existing legacy object');
SELECT throws_ok($$UPDATE storage.objects SET name='registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/7' WHERE bucket_id='order-files' AND name='cp243-fixture/source'$$,'42501',NULL,'UPDATE WITH CHECK rejects moving another namespace into legacy identity');
SELECT throws_ok($$SELECT public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/1','synthetic.pdf')$$,'42501',NULL,'older Registered RPC cannot adopt legacy object');
INSERT INTO cp243_tickets VALUES
 ('registered',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000243101','synthetic.pdf','application/pdf',7));
SELECT ok((SELECT value->>'path' LIKE '%/'||(value->>'attempt_id') FROM cp243_tickets WHERE label='registered'),'managed path binds immutable attempt UUID');
SELECT throws_ok($$INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files',value->>'path' FROM cp243_tickets WHERE label='registered'$$,'42501',NULL,'browser cannot write managed attempt namespace');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.register_guest_staged_file('00000000-0000-4000-8000-000000243020',repeat('a',64),'walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243201/1','synthetic.pdf')$$,'55000','Managed upload registration required','old Guest facade/RPC blocked by DB even if app flag is off');
SELECT throws_ok($$SELECT public.register_guest_staged_file('00000000-0000-4000-8000-000000243020',repeat('b',64),'walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243201/1','synthetic.pdf')$$,'28000',NULL,'invalid Guest credentials still fail authentication');
-- Residual-risk demonstration only: privileged provider-style metadata writes
-- bypass RLS. This is not a signed-token HTTP test or a finality guarantee.
SELECT lives_ok($$INSERT INTO storage.objects(bucket_id,name,metadata,version) VALUES('order-files','walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243201/2','{"size":7,"mimetype":"application/pdf"}','mock-outstanding-capability')$$,'privileged legacy Storage admission remains outside browser RLS fence');
INSERT INTO cp243_tickets VALUES('guest',public.issue_guest_draft_upload('00000000-0000-4000-8000-000000243020',repeat('a',64),'00000000-0000-4000-8000-000000243201','synthetic.pdf','application/pdf',7));
INSERT INTO cp243_claims SELECT label,public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp243_tickets;
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp243_tickets WHERE label='registered'$$,'PT409',NULL,'ticket replay denied');
SELECT is(public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid),true,'managed Storage start still authorized') FROM cp243_claims WHERE label='registered';
SELECT is(public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid),true,'Guest managed Storage start still authorized') FROM cp243_claims WHERE label='guest';
-- Mock provider metadata written as trusted operator; no network or real object.
RESET ROLE;
INSERT INTO storage.objects(id,bucket_id,name,metadata,version)
 SELECT (value->>'attempt_id')::uuid,'order-files',value->>'path','{"size":7,"mimetype":"application/pdf"}','mock-managed-'||label FROM cp243_tickets;
SET LOCAL ROLE service_role;
SELECT is(public.observe_managed_draft_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid,'accepted',(value->>'attempt_id')::uuid),true,'mock acceptance recorded without model finality') FROM cp243_claims;
SELECT lives_ok($$SELECT public.register_managed_guest_draft_file('00000000-0000-4000-8000-000000243020',repeat('a',64),(value->>'attempt_id')::uuid) FROM cp243_tickets WHERE label='guest'$$,'Guest managed registration retained');
-- Each real RPC commits under its own principal. Flush the Guest deferred
-- receipt while still in its service context before switching to customer.
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000243010"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.register_managed_registered_draft_file((value->>'attempt_id')::uuid) FROM cp243_tickets WHERE label='registered'$$,'Registered managed registration retained');
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
INSERT INTO cp243_tickets VALUES
 ('duplicate-a',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000243101','synthetic.pdf','application/pdf',7)),
 ('duplicate-b',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000243101','synthetic.pdf','application/pdf',7));
SELECT isnt((SELECT value->>'path' FROM cp243_tickets WHERE label='duplicate-a'),(SELECT value->>'path' FROM cp243_tickets WHERE label='duplicate-b'),'same logical slot attempts have unique physical paths');
RESET ROLE;
SELECT is(pg_temp.cp243_probe('attempt',(value->>'attempt_id')::uuid)->>'state','uncertain','accepted operational receipt does not manufacture finality') FROM cp243_tickets WHERE label IN ('registered','guest');
SELECT pg_temp.cp243_probe('rotate');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp243_tickets WHERE label='duplicate-a'$$,'PT409','Stale logical file generation','stale generation cannot dispatch');
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp243_tickets WHERE label='duplicate-b'$$,'PT409','Stale logical file generation','other stale generation cannot dispatch');
RESET ROLE;
SELECT ok(NOT has_function_privilege('authenticated','public.register_guest_staged_file(uuid,text,text,text)','EXECUTE'),'browser never gains Guest service RPC');
SELECT ok(NOT has_function_privilege('anon','public.register_guest_staged_file(uuid,text,text,text)','EXECUTE'),'anonymous never gains Guest service RPC');
SELECT ok(NOT has_function_privilege('authenticated','public.observe_managed_draft_write(uuid,uuid,text,uuid)','EXECUTE'),'browser cannot assert acceptance');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_abandoned_drafts.coordinator','UPDATE'),'service cannot enable gate');
SELECT ok(NOT has_function_privilege('service_role','public.cp03a_legacy_storage_writes_allowed()','EXECUTE'),'policy helper does not expand service RPC authority');
SELECT ok(NOT has_schema_privilege('anon','swiftpress_abandoned_drafts','USAGE'),'policy helper grants no anonymous private-schema access');
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_abandoned_drafts','USAGE'),'policy helper grants no browser private-schema access');
SELECT is(pg_temp.cp243_probe('config')->>'deletion_enabled','false','deletion remains disabled');
SELECT is(pg_temp.cp243_probe('config')->>'schedule_enabled','false','scheduling remains disabled');
SELECT is(pg_temp.cp243_probe('config')->>'eligibility_enabled','false','cleanup eligibility remains disabled');
SELECT is(pg_temp.cp243_probe('config')->>'writer_model_accepted','false','writer finality remains unaccepted');
SELECT pg_temp.cp243_probe('disable');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000243010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.can_stage_registered_customer_storage_object('registered/00000000-0000-4000-8000-000000243010/00000000-0000-4000-8000-000000243101/3'),true,'disabling gate restores legacy authorization for a free slot');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.register_guest_staged_file('00000000-0000-4000-8000-000000243020',repeat('a',64),'walk-in/00000000-0000-4000-8000-000000243020/00000000-0000-4000-8000-000000243201/2','synthetic.pdf')$$,'disabled mode restores Guest legacy registration; disabling is not provider closure');
RESET ROLE;
SELECT is((SELECT count(*) FROM ((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp243_members)
 UNION ALL (SELECT * FROM cp243_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)) d),0::bigint,'temporary test membership restored');
SET CONSTRAINTS ALL IMMEDIATE;
SELECT * FROM finish();
ROLLBACK;
