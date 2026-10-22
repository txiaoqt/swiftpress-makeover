-- ISOLATED ONLY, UNEXECUTED. Requires explicit approval of migrations 140000 /
-- 150000 AND this rollback-only fixture authority. No Storage operations.
-- Synthetic proof below tests DB predicates, NEVER physical writer finality.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable test opt-in required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(30);
CREATE TEMP TABLE cp235_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM cp235_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole) THEN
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
CREATE FUNCTION pg_temp.cp235_fixture(p_action text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v jsonb; v_execution uuid; v_result boolean;
BEGIN
 IF p_action='enable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET eligibility_enabled=true,deletion_enabled=true WHERE singleton;
 ELSIF p_action='proof' THEN
  INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,state,admission_closed_at,finality_verified_at,finality_reference)
  VALUES('00000000-0000-4000-8000-000000235101','00000000-0000-4000-8000-000000235201',1,
   'order-files','registered/00000000-0000-4000-8000-000000235010/00000000-0000-4000-8000-000000235101/1',
   'registered_direct','resolved',clock_timestamp(),clock_timestamp(),'SYNTHETIC ONLY; NO PHYSICAL PROOF');
 ELSIF p_action='queue' THEN
  SELECT to_jsonb(q) INTO v FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE file_id='00000000-0000-4000-8000-000000235201';
 ELSIF p_action='catalog_only_finalize' THEN
  -- A subtransaction probes the real finalizer while preserving the existing
  -- retry/lease regression fixture. Local variables survive this deliberate
  -- rollback; pgTAP assertions execute OUTSIDE it. No physical proof is seeded.
  BEGIN
   SELECT execution_id INTO v_execution FROM swiftpress_abandoned_drafts.cleanup_queue
    WHERE file_id='00000000-0000-4000-8000-000000235201' AND state='leased';
   IF v_execution IS NULL THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Synthetic active claim required'; END IF;
   IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
    AND name='registered/00000000-0000-4000-8000-000000235010/00000000-0000-4000-8000-000000235101/1') THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Synthetic catalog absence required'; END IF;
   v_result:=public.finalize_abandoned_draft_file_cleanup(v_execution);
   SELECT jsonb_build_object('finalized',v_result,'state',q.state,'blocked_reason',q.blocked_reason,
    'idempotent_result',public.finalize_abandoned_draft_file_cleanup(v_execution)) INTO v
    FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.file_id='00000000-0000-4000-8000-000000235201';
   RAISE EXCEPTION USING ERRCODE='PZ235',MESSAGE='Rollback synthetic finalizer probe';
  EXCEPTION WHEN SQLSTATE 'PZ235' THEN NULL;
  END;
 ELSIF p_action='mutate' THEN
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET manifest='{}' WHERE file_id='00000000-0000-4000-8000-000000235201';
 ELSIF p_action='delete' THEN
  DELETE FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id='00000000-0000-4000-8000-000000235201';
 ELSIF p_action='retry_due' THEN
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE file_id='00000000-0000-4000-8000-000000235201';
 ELSIF p_action='expire_executor' THEN
  -- Keep the lease > creation CHECK intact, while making it definitely past.
  UPDATE swiftpress_abandoned_drafts.executions SET created_at=clock_timestamp()-interval '10 minutes',lease_until=clock_timestamp()-interval '1 minute' WHERE state='active';
 ELSE RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Unknown fixture action'; END IF;
 RETURN coalesce(v,'{}'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp235_fixture(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp235_fixture(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000235001','CP235 isolated','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000235010','authenticated','authenticated','cp235@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000235010','Synthetic CP235','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000235101','00000000-0000-4000-8000-000000235001','00000000-0000-4000-8000-000000235010','bw_print','registered','draft');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 VALUES('00000000-0000-4000-8000-000000235201','00000000-0000-4000-8000-000000235101',1,'registered','synthetic.pdf','application/pdf','pdf',1,
  'order-files','registered/00000000-0000-4000-8000-000000235010/00000000-0000-4000-8000-000000235101/1');
CREATE TEMP TABLE cp235_batches(label text PRIMARY KEY,batch jsonb);
GRANT SELECT,INSERT ON cp235_batches TO service_role;
-- 1-5: security and input validation with deletion disabled.
SELECT ok(NOT has_function_privilege('authenticated','public.enqueue_abandoned_draft_file_cleanup(uuid)','EXECUTE'),'customer cannot enqueue');
SELECT ok(NOT has_function_privilege('anon','public.enqueue_abandoned_draft_file_cleanup(uuid)','EXECUTE'),'anonymous caller cannot enqueue');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'service remains RPC-only');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000235201'),false,'disabled eligibility cannot create work');
SELECT throws_ok($$SELECT public.enqueue_abandoned_draft_file_cleanup(NULL)$$,'22023','Exact file identity required','null identity denied');
RESET ROLE;
SELECT pg_temp.cp235_fixture('enable');
SET LOCAL ROLE service_role;
-- 6-7: an active draft and then an abandoned legacy file remain protected.
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000235201'),false,'active draft cannot enqueue');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000235010"}',true);
SET LOCAL ROLE authenticated;
SELECT public.cancel_registered_draft_for_exit('00000000-0000-4000-8000-000000235101');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000235201'),false,'abandonment does not prove legacy writer finality');
RESET ROLE;
SELECT pg_temp.cp235_fixture('proof');
SET LOCAL ROLE service_role;
-- 8-9: synthetic proof permits exact enqueue; duplicate enqueue is idempotent.
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000235201'),true,'synthetic closed-writer predicate permits exact abandoned file');
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000235201'),true,'enqueue retry is idempotent');
RESET ROLE;
-- 10-12: actual private constraints through rollback-only restricted helper.
SELECT is(pg_temp.cp235_fixture('queue')->>'state','ready','work is durable');
SELECT throws_ok($$SELECT pg_temp.cp235_fixture('mutate')$$,'55000','Cleanup manifest is immutable','manifest cannot be replaced');
SELECT throws_ok($$SELECT pg_temp.cp235_fixture('delete')$$,'55000','Cleanup tombstones are permanent','identity tombstone cannot be removed');
SET LOCAL ROLE service_role;
INSERT INTO cp235_batches VALUES('first',public.claim_abandoned_draft_file_cleanup(10,20,3));
-- 13-16: bounded exact claim, last-moment recheck and global exclusion.
SELECT is(jsonb_array_length(batch->'claims'),1,'one exact file claimed') FROM cp235_batches WHERE label='first';
SELECT is(jsonb_array_length(public.claim_abandoned_draft_file_cleanup(10,20,3)->'claims'),0,'concurrent executor excluded');
SELECT is(public.recheck_abandoned_draft_file_cleanup((batch->>'execution_id')::uuid)->'claims'->0->>'manifest_digest',batch->'claims'->0->>'manifest_digest','recheck preserves manifest') FROM cp235_batches WHERE label='first';
RESET ROLE;
INSERT INTO cp235_batches VALUES('catalog_only_probe',pg_temp.cp235_fixture('catalog_only_finalize'));
SELECT is(batch->>'finalized','false','catalog-only absence cannot finalize an otherwise valid claim') FROM cp235_batches WHERE label='catalog_only_probe';
SELECT is(batch->>'state','review','unverified physical outcome is durably held for review') FROM cp235_batches WHERE label='catalog_only_probe';
SELECT is(batch->>'blocked_reason','physical_verification_unavailable','review records the missing trusted verification capability') FROM cp235_batches WHERE label='catalog_only_probe';
SELECT is(batch->>'idempotent_result','false','repeated unverified finalization never reports success') FROM cp235_batches WHERE label='catalog_only_probe';
SET LOCAL ROLE service_role;
SELECT is(public.retry_abandoned_draft_file_cleanup((batch->>'execution_id')::uuid),true,'retry persisted') FROM cp235_batches WHERE label='first';
RESET ROLE;
-- 17-18: bounded retry, no immediate reclaim.
SELECT is(pg_temp.cp235_fixture('queue')->>'attempts','1','first attempt counted exactly once');
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.claim_abandoned_draft_file_cleanup(10,20,3)->'claims'),0,'retry backoff enforced');
RESET ROLE;
SELECT pg_temp.cp235_fixture('retry_due');
SET LOCAL ROLE service_role;
INSERT INTO cp235_batches VALUES('second',public.claim_abandoned_draft_file_cleanup(10,20,3));
-- 19-20: retry preserves original physical manifest and digest.
SELECT is((SELECT batch->'claims'->0->'objects' FROM cp235_batches WHERE label='second'),(SELECT batch->'claims'->0->'objects' FROM cp235_batches WHERE label='first'),'retry never resnapshots physical identity');
SELECT is(public.retry_abandoned_draft_file_cleanup((batch->>'execution_id')::uuid),true,'second retry persisted') FROM cp235_batches WHERE label='second';
RESET ROLE;
SELECT pg_temp.cp235_fixture('retry_due');
SET LOCAL ROLE service_role;
INSERT INTO cp235_batches VALUES('third',public.claim_abandoned_draft_file_cleanup(10,20,3));
RESET ROLE;
SELECT pg_temp.cp235_fixture('expire_executor');
SET LOCAL ROLE service_role;
-- 21-23: uncertainty does not release exclusion or permit finalization.
SELECT is(public.retry_abandoned_draft_file_cleanup((batch->>'execution_id')::uuid),false,'expired executor requires review') FROM cp235_batches WHERE label='third';
SELECT is(jsonb_array_length(public.claim_abandoned_draft_file_cleanup(10,20,3)->'claims'),0,'uncertain executor retains global exclusion');
SELECT throws_ok($$SELECT public.finalize_abandoned_draft_file_cleanup((SELECT (batch->>'execution_id')::uuid FROM cp235_batches WHERE label='third'))$$,'55000','CP03A blocked: no authorized cleanup execution','expired authority cannot finalize');
RESET ROLE;
-- 24-26: durable review, three-attempt ceiling, exact membership restoration.
SELECT is(pg_temp.cp235_fixture('queue')->>'state','review','uncertain work retained for review');
SELECT is(pg_temp.cp235_fixture('queue')->>'attempts','3','automatic attempts bounded at three');
SELECT is((SELECT count(*) FROM ((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp235_members)
 UNION ALL (SELECT * FROM cp235_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)) d),0::bigint,'temporary fixture membership restored exactly');
SELECT * FROM finish();
ROLLBACK;
