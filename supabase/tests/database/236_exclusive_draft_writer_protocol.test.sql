-- ISOLATED ONLY. No physical Storage operations. SQL application and temporary
-- owner fixture authority both require approval. These assertions test durable
-- admission, NOT Storage completion or physical finality.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable test opt-in required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(28);
CREATE TEMP TABLE cp236_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM cp236_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unexpected test membership baseline'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
-- The membership table above materializes this backend's temporary schema.
-- pg_temp is a lookup alias, not the catalog name accepted by GRANT ON SCHEMA.
-- CREATE is needed only for the restricted-owner test helper; all rolls back.
DO $fixture_temp_schema$
DECLARE v_schema name;
BEGIN
 SELECT nspname INTO STRICT v_schema FROM pg_catalog.pg_namespace
  WHERE oid=pg_catalog.pg_my_temp_schema();
 EXECUTE pg_catalog.format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',v_schema);
END $fixture_temp_schema$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp236_fixture(p_action text,p_attempt uuid DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v jsonb;
BEGIN
 IF p_action='enable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true WHERE singleton;
 ELSIF p_action='rotate' THEN UPDATE swiftpress_abandoned_drafts.slots SET generation=gen_random_uuid()
  WHERE submission_id='00000000-0000-4000-8000-000000236101' AND file_sequence=1;
 ELSIF p_action='mutate_identity' THEN UPDATE swiftpress_abandoned_drafts.writes SET object_path=object_path||'/replacement'
  WHERE attempt_id=p_attempt AND submission_id='00000000-0000-4000-8000-000000236101';
 ELSIF p_action='config' THEN SELECT to_jsonb(c) INTO v FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;
 ELSIF p_action='attempt' THEN
  SELECT to_jsonb(w) INTO v FROM swiftpress_abandoned_drafts.writes w WHERE attempt_id=p_attempt
   AND submission_id='00000000-0000-4000-8000-000000236101';
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Synthetic attempt required'; END IF;
 ELSE RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Unknown fixture action'; END IF;
 RETURN coalesce(v,'{}'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp236_fixture(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp236_fixture(text,uuid) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000236001','CP236 isolated','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000236010','authenticated','authenticated','cp236@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000236010','Synthetic CP236','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000236101','00000000-0000-4000-8000-000000236001','00000000-0000-4000-8000-000000236010','bw_print','registered','draft');
CREATE TEMP TABLE cp236_tickets(label text PRIMARY KEY,value jsonb);
CREATE TEMP TABLE cp236_claims(label text PRIMARY KEY,value jsonb);
GRANT SELECT,INSERT ON cp236_tickets,cp236_claims TO authenticated,service_role;
-- disabled defaults and privilege separation.
SELECT is(pg_temp.cp236_fixture('config')->>'writer_boundary_enabled','false','exclusive writer defaults disabled');
SELECT is(pg_temp.cp236_fixture('config')->>'writer_model_accepted','false','no provider model is accepted by installation');
SELECT ok(NOT has_function_privilege('authenticated','public.claim_managed_draft_write(uuid,text)','EXECUTE'),'browser cannot claim the trusted writer');
SELECT ok(NOT has_function_privilege('authenticated','public.observe_managed_draft_write(uuid,uuid,text,uuid)','EXECUTE'),'browser cannot report Storage acceptance');
SELECT pg_temp.cp236_fixture('enable');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000236010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO cp236_tickets VALUES
 ('one',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000236101','synthetic.pdf','application/pdf',7)),
 ('two',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000236101','synthetic.pdf','application/pdf',7)),
 ('three',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000236101','synthetic.pdf','application/pdf',7)),
 ('four',public.issue_registered_draft_upload('00000000-0000-4000-8000-000000236101','synthetic.pdf','application/pdf',7));
-- attempts share a logical slot, never a physical identity.
SELECT isnt((SELECT value->>'path' FROM cp236_tickets WHERE label='one'),(SELECT value->>'path' FROM cp236_tickets WHERE label='two'),'duplicate attempts receive distinct physical paths');
SELECT is(split_part(value->>'path','/',4),'1','logical slot remains authoritative') FROM cp236_tickets WHERE label='one';
SELECT throws_ok($$SELECT public.issue_registered_draft_upload('00000000-0000-4000-8000-000000236999','synthetic.pdf','application/pdf',7)$$,'42501','Owned draft required','cross-customer/absent draft cannot issue a ticket');
SELECT is(public.cancel_managed_registered_upload((value->>'attempt_id')::uuid),true,'explicit upload cancellation closes adoption') FROM cp236_tickets WHERE label='four';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO cp236_claims SELECT label,public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp236_tickets WHERE label IN ('one','two');
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp236_tickets WHERE label='four'$$,'PT409','Writer ticket unavailable or consumed','canceled attempt cannot dispatch bytes');
-- durable one-use and generation fences, without sending Storage bytes.
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp236_tickets WHERE label='one'$$,'PT409','Writer ticket unavailable or consumed','ticket cannot admit a second writer');
SELECT throws_ok($$SELECT public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,'00000000-0000-4000-8000-000000236999') FROM cp236_claims WHERE label='one'$$,'PT409','Storage writer already started or closed','stale generation rejected');
SELECT is(public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid),true,'one Storage dispatch can be admitted') FROM cp236_claims WHERE label='one';
SELECT throws_ok($$SELECT public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid) FROM cp236_claims WHERE label='one'$$,'PT409','Storage writer already started or closed','same physical attempt cannot dispatch twice');
SELECT is(public.observe_managed_draft_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid,'uncertain'),true,'uncertainty is durable') FROM cp236_claims WHERE label='one';
SELECT throws_ok($$SELECT public.observe_managed_draft_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid,'accepted','00000000-0000-4000-8000-000000236777') FROM cp236_claims WHERE label='one'$$,'PT409','Writer observation conflicts with durable phase','late callback cannot revive uncertain work');
SELECT throws_ok($$SELECT public.observe_managed_draft_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid,'not_started') FROM cp236_claims WHERE label='one'$$,'PT409','Writer observation conflicts with durable phase','aborted request cannot erase started writer');
-- an actual no-dispatch outcome closes admission, not provider finality.
SELECT is(public.observe_managed_draft_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid,'not_started'),true,'confirmed pre-dispatch closure recorded') FROM cp236_claims WHERE label='two';
SELECT throws_ok($$SELECT public.start_managed_draft_storage_write((value->>'attempt_id')::uuid,(value->>'generation')::uuid) FROM cp236_claims WHERE label='two'$$,'PT409','Storage writer already started or closed','closed pre-dispatch attempt cannot restart');
RESET ROLE;
-- neither observation nor elapsed time silently accepts a writer model.
SELECT is(pg_temp.cp236_fixture('attempt',(value->>'attempt_id')::uuid)->>'state','uncertain','uncertain attempt retained') FROM cp236_tickets WHERE label='one';
SELECT is(pg_temp.cp236_fixture('attempt',(value->>'attempt_id')::uuid)->>'state','uncertain','model acceptance is still required') FROM cp236_tickets WHERE label='two';
SELECT throws_ok($$SELECT pg_temp.cp236_fixture('mutate_identity',(value->>'attempt_id')::uuid) FROM cp236_tickets WHERE label='one'$$,'55000','Managed write identity is immutable','physical identity cannot be replaced');
SELECT pg_temp.cp236_fixture('rotate');
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp236_tickets WHERE label='three'$$,'PT409','Stale logical file generation','old slot participation cannot upload after replacement generation');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000236010"}',true);
SET LOCAL ROLE authenticated;
-- authoritative LEAVE closes even an issued but unconsumed ticket.
SELECT is(public.cancel_registered_draft_for_exit('00000000-0000-4000-8000-000000236101'),'accepted','LEAVE closes future admission');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
-- stale admission and orphan cleanup remain fail closed.
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp236_tickets WHERE label='three'$$,'55000','Write admission closed','issued ticket cannot start after abandonment');
SELECT is(public.enqueue_abandoned_draft_orphan_cleanup((value->>'attempt_id')::uuid),false,'uncertain orphan cannot enqueue') FROM cp236_tickets WHERE label='one';
RESET ROLE;
-- all physical execution gates remain disabled; membership restored.
SELECT is(pg_temp.cp236_fixture('config')->>'deletion_enabled','false','physical deletion remains disabled');
SELECT is(pg_temp.cp236_fixture('config')->>'writer_model_accepted','false','no test has manufactured provider acceptance');
SELECT is((SELECT count(*) FROM ((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp236_members)
 UNION ALL (SELECT * FROM cp236_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)) d),0::bigint,'temporary test membership restored exactly');
SELECT * FROM finish();
ROLLBACK;
