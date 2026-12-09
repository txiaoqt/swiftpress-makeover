-- Disposable-local synthetic cancellation lifecycle verification. Never calls Storage DELETE or a provider.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000';
 END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031101'||n)::uuid,'authenticated','authenticated','backend-311-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000311112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000311012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311012"}',true);
CREATE TEMP TABLE backend311_branch(branch uuid);
GRANT SELECT,INSERT ON backend311_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend311_branch SELECT public.create_branch_with_invited_admin('Backend 311 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000311013','Synthetic branch admin','00000000-0000-4000-8000-000000311112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000311013',branch,
 '00000000-0000-4000-8000-000000311112','00000000-0000-4000-8000-000000311211',action)
 FROM backend311_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000311013',branch,
 '00000000-0000-4000-8000-000000311112','00000000-0000-4000-8000-000000311212','login') FROM backend311_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000311010','authenticated','authenticated','backend311@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000311010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend311_branch);


CREATE TEMP TABLE exit311_ids(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON exit311_ids TO authenticated,service_role;
GRANT SELECT ON exit311_ids TO swiftpress_registered_order_owner;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'draft',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'book_binding');

RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
CREATE FUNCTION pg_temp.exit311_setup(p_guest boolean,p_number integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); gid uuid:=gen_random_uuid(); fid uuid:=gen_random_uuid();
BEGIN
 IF p_guest THEN INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
 VALUES(gid,(SELECT branch FROM backend311_branch),extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '1 hour'); END IF;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,configuration_locked_at)
 VALUES(sid,(SELECT branch FROM backend311_branch),CASE WHEN NOT p_guest THEN '00000000-0000-4000-8000-000000311010'::uuid END,
 CASE WHEN p_guest THEN gid END,'book_binding',CASE WHEN p_guest THEN 'walk_in'::public.order_type ELSE 'registered'::public.order_type END,
 'payment_pending','a4',1,10,100,0,0,100,'{"version":1,"service_code":"book_binding","locked_total_amount":"100.00","locked_at":"2026-12-07T00:00:00Z"}',now(),now());
 INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
 VALUES(fid,sid,1,CASE WHEN p_guest THEN 'walk_in_temporary'::public.storage_scope ELSE 'registered'::public.storage_scope END,
 'synthetic.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files',
 CASE WHEN p_guest THEN 'walk-in/'||gid::text ELSE 'registered/00000000-0000-4000-8000-000000311010' END||'/'||sid::text||'/1',10,'valid');
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount,metadata)
 VALUES(sid,'book_binding_base','book_binding','Synthetic',1,100,'{}');
 RETURN sid;
END $f$;
-- Reproduce the actual overlap without calling a provider or Storage.
INSERT INTO exit311_ids SELECT 'retired-guest',pg_temp.exit311_setup(true,316);
INSERT INTO exit311_ids SELECT 'retired-registered',pg_temp.exit311_setup(false,317);
INSERT INTO exit311_ids SELECT 'fresh-guest',pg_temp.exit311_setup(true,318);
INSERT INTO exit311_ids SELECT 'uncertain-guest',pg_temp.exit311_setup(true,319);
INSERT INTO exit311_ids SELECT 'protected-active',pg_temp.exit311_setup(true,320);
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version)
 SELECT id,'book_binding','queued','synthetic316' FROM public.order_files
 WHERE submission_id IN (SELECT id FROM exit311_ids WHERE label LIKE 'retired-%' OR label='fresh-guest');
SELECT public.open_customer_order_session(id,guest_session_id) FROM public.order_submissions
 WHERE id IN (SELECT id FROM exit311_ids WHERE label IN ('retired-guest','fresh-guest','uncertain-guest','protected-active'));
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT SELECT ON exit311_ids TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
-- Synthetic predicate evidence only; this fixture never claims physical deletion.
INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,state,admission_closed_at,finality_verified_at,finality_reference)
 SELECT f.submission_id,f.id,f.file_sequence,f.original_bucket,f.original_object_path,CASE WHEN f.storage_scope='walk_in_temporary' THEN 'guest_signed' ELSE 'registered_direct' END,'resolved',clock_timestamp(),clock_timestamp(),'SYNTHETIC 316 ONLY; NO PHYSICAL PROOF'
 FROM public.order_files f WHERE f.submission_id IN (SELECT id FROM exit311_ids WHERE label LIKE 'retired-%' OR label IN ('fresh-guest','protected-active'));
INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,eventual_policy,state,blocked_reason)
 SELECT f.id,f.submission_id,clock_timestamp()-interval '1 day',jsonb_build_object('source_type','legacy','resource_kind','file','path',f.original_object_path,'objects',jsonb_build_array(jsonb_build_object('bucket',f.original_bucket,'path',f.original_object_path))),repeat('3',64),true,'review','eventual_protected'
 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
 WHERE s.id IN (SELECT id FROM exit311_ids WHERE label LIKE 'retired-%' OR label='protected-active');
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
CREATE TEMP TABLE tombstone316_before AS SELECT to_jsonb(q) value FROM swiftpress_abandoned_drafts.cleanup_queue q;
SELECT public.request_customer_order_cancellation(s.id,s.guest_session_id) FROM public.order_submissions s
 WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-guest');
CREATE TEMP TABLE claim316 AS SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid') value;
SELECT lives_ok($$SELECT public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM claim316),'[]')$$,'retired Guest cancellation completes instead of tombstone exception');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-guest')),'expired','retired Guest setup becomes terminal');
SELECT is((SELECT a.error_code FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=(SELECT id FROM exit311_ids WHERE label='retired-guest')),'canceled','retired Guest queued analysis is stopped');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
SELECT public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='retired-registered'));
SELECT public.request_customer_order_cancellation((SELECT id FROM exit311_ids WHERE label='retired-registered'));
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
TRUNCATE claim316;
INSERT INTO claim316 SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT lives_ok($$SELECT public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM claim316),'[]')$$,'retired Registered cancellation also completes');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-registered')),'expired','retired Registered setup becomes terminal');
SELECT ok(NOT EXISTS((SELECT to_jsonb(q) FROM swiftpress_abandoned_drafts.cleanup_queue q EXCEPT SELECT value FROM tombstone316_before) UNION ALL (SELECT value FROM tombstone316_before EXCEPT SELECT to_jsonb(q) FROM swiftpress_abandoned_drafts.cleanup_queue q)),'cancellation never alters cleanup authority or manifests');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
SELECT is(swiftpress_abandoned_drafts.cleanup_due(q.file_id),q.due_at,'confirmed cancellation retains existing cleanup due identity without waiting 24 hours')
 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE public.customer_order_cancelled(q.submission_id);
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
-- A new cancellation without an existing manifest must also bypass only the
-- legacy time delay, while active work remains protected.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
SELECT ok(swiftpress_abandoned_drafts.cleanup_due(f.id) IS NULL,'actively placed new Guest order remains protected before cancellation') FROM public.order_files f WHERE f.submission_id=(SELECT id FROM exit311_ids WHERE label='fresh-guest');
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT public.request_customer_order_cancellation(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='fresh-guest');
TRUNCATE claim316;
INSERT INTO claim316 SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM claim316),'[]'),true,'new Guest cancellation completes without an old cleanup manifest');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
SELECT ok(swiftpress_abandoned_drafts.cleanup_due(f.id) IS NOT NULL,'confirmed new cancellation is immediately eligible after proven write finality') FROM public.order_files f WHERE f.submission_id=(SELECT id FROM exit311_ids WHERE label='fresh-guest');
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT public.request_customer_order_cancellation(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='uncertain-guest');
TRUNCATE claim316;
INSERT INTO claim316 SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM claim316),'[]'),true,'business cancellation can finish while physical writer finality is uncertain');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
SELECT ok(swiftpress_abandoned_drafts.cleanup_due(f.id) IS NULL,'missing writer-finality proof still blocks physical cleanup after cancellation') FROM public.order_files f WHERE f.submission_id=(SELECT id FROM exit311_ids WHERE label='uncertain-guest');
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT throws_ok($$UPDATE public.order_submissions SET quantity=2 WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-guest')$$,'55000',NULL,'retired preferences cannot be edited');
SELECT throws_ok($$UPDATE public.order_submissions SET status='draft' WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-guest')$$,'55000',NULL,'retired setup cannot be resurrected');
SELECT throws_ok($$UPDATE public.order_files SET original_object_path='foreign/reused' WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='retired-guest')$$,'55000',NULL,'retired physical identity cannot be rewritten');
SELECT throws_ok($$UPDATE public.file_analyses SET status='processing' WHERE file_id IN (SELECT id FROM public.order_files WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='retired-guest'))$$,'55000',NULL,'retired analysis cannot restart');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SELECT throws_ok($$UPDATE public.order_submissions SET status='expired' WHERE id=(SELECT id FROM exit311_ids WHERE label='retired-guest')$$,'55000',NULL,'customer context cannot use worker terminal exception');
SELECT ok(NOT has_function_privilege('anon','swiftpress_customer_exit.permits_retired_cancellation(uuid)','EXECUTE'),'anonymous cannot invoke terminal compatibility helper');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_customer_exit.permits_retired_cancellation(uuid)','EXECUTE'),'customer cannot invoke terminal compatibility helper');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_customer_exit.permits_retired_cancellation(uuid)','EXECUTE'),'service API cannot directly invoke private helper');
SELECT ok(NOT has_table_privilege('swiftpress_function_owner','swiftpress_customer_exit.sessions','SELECT'),'correction does not broaden internal table grants');

-- Historical submissions must not repeatedly enter the nested eligibility path.
RESET ROLE;
INSERT INTO public.order_submissions(branch_id,customer_id,service_code,order_type,status)
 SELECT (SELECT branch FROM backend311_branch),'00000000-0000-4000-8000-000000311010','book_binding','registered','expired' FROM generate_series(1,1000);
INSERT INTO public.order_submissions(branch_id,customer_id,service_code,order_type,status)
 SELECT (SELECT branch FROM backend311_branch),'00000000-0000-4000-8000-000000311010','book_binding','registered','draft' FROM generate_series(1,31);
ANALYZE public.order_submissions;
CREATE TEMP TABLE logout316_results(n integer,value jsonb,elapsed_ms numeric);
GRANT SELECT,INSERT ON logout316_results TO authenticated;
SET LOCAL ROLE authenticated;
SET LOCAL statement_timeout='5s';
WITH started AS MATERIALIZED(SELECT clock_timestamp() at),
 result AS MATERIALIZED(SELECT at,public.cancel_registered_customer_drafts_for_logout(10) value FROM started)
 INSERT INTO logout316_results SELECT 1,value,extract(epoch FROM clock_timestamp()-at)*1000 FROM result;
WITH started AS MATERIALIZED(SELECT clock_timestamp() at),
 result AS MATERIALIZED(SELECT at,public.cancel_registered_customer_drafts_for_logout(10) value FROM started)
 INSERT INTO logout316_results SELECT 2,value,extract(epoch FROM clock_timestamp()-at)*1000 FROM result;
WITH started AS MATERIALIZED(SELECT clock_timestamp() at),
 result AS MATERIALIZED(SELECT at,public.cancel_registered_customer_drafts_for_logout(10) value FROM started)
 INSERT INTO logout316_results SELECT 3,value,extract(epoch FROM clock_timestamp()-at)*1000 FROM result;
WITH started AS MATERIALIZED(SELECT clock_timestamp() at),
 result AS MATERIALIZED(SELECT at,public.cancel_registered_customer_drafts_for_logout(10) value FROM started)
 INSERT INTO logout316_results SELECT 4,value,extract(epoch FROM clock_timestamp()-at)*1000 FROM result;
SET LOCAL statement_timeout='30s';
SELECT is((SELECT (value->>'accepted')::integer FROM logout316_results WHERE n=1),10,'first batch is bounded to ten despite 1000 historical submissions');
SELECT is((SELECT (value->>'remaining')::boolean FROM logout316_results WHERE n=3),true,'backlog after three batches remains truthful');
SELECT is((SELECT (value->>'remaining')::boolean FROM logout316_results WHERE n=4),false,'explicit continuation drains the remaining own-account backlog');
SELECT is((SELECT sum((value->>'accepted')::integer) FROM logout316_results),32::bigint,'account-wide logout cancels all 32 own active drafts');
SELECT diag('Logout 1000-history / 32-active batch milliseconds: '||(SELECT string_agg(round(elapsed_ms,2)::text,', ' ORDER BY n) FROM logout316_results));
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_submissions WHERE customer_id='00000000-0000-4000-8000-000000311010' AND status='expired'),1001::bigint,'historical and previously cancelled submissions are preserved');
-- Exercise the actual retry claimant with synthetic local controls only.
-- No Storage API call or absence/deletion result is manufactured.
-- A probe-only claim must never authorize a delete dispatch.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,eligibility_enabled=true,deletion_enabled=true,
 schedule_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true,writer_model_accepted=true,
 writer_model_image_digest='sha256:'||repeat('a',64),writer_model_reference='SYNTHETIC 316 ONLY; NO PHYSICAL PROOF' WHERE singleton;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
CREATE TEMP TABLE cleanup316_retry AS SELECT public.claim_abandoned_operational_retry() value;
SELECT diag('Protected-cancellation retry result: '||(SELECT coalesce(value::text,'NULL') FROM cleanup316_retry));
SELECT ok((SELECT value IS NOT NULL FROM cleanup316_retry),'previously protected confirmed cancellation is revisited by the existing worker');
SELECT is((SELECT (value->>'probe_only')::boolean FROM cleanup316_retry),true,'missing synthetic object permits only a probe, never a delete');
SELECT is(public.dispatch_abandoned_operational_retry((SELECT (value->>'execution_id')::uuid FROM cleanup316_retry),(SELECT (value->>'claim_id')::uuid FROM cleanup316_retry),true),false,'probe-only claim cannot authorize a delete dispatch');
SELECT is((SELECT count(*) FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state='done'),0::bigint,'claim does not fabricate physical deletion completion');
SELECT is(q.blocked_reason,'eventual_protected','retry claimant does not rearm an actively placed order') FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=(SELECT id FROM exit311_ids WHERE label='protected-active');
SELECT is(q.next_attempt_at,(SELECT (value->>'next_attempt_at')::timestamptz FROM tombstone316_before WHERE value->>'submission_id'=q.submission_id::text),'active-order review deadline remains unchanged') FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=(SELECT id FROM exit311_ids WHERE label='protected-active');
SELECT * FROM finish();
ROLLBACK;
