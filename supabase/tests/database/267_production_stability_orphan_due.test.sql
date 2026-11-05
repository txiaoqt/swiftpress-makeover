-- SP-STAB-01 rollback-only regression. Run only in an isolated local replay.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000';
 END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(25);
CREATE TEMP TABLE stab267_metadata AS SELECT proowner,proacl,proconfig,provolatile,prosecdef,prorettype
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO STRICT ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.stab267_due(uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_drafts.orphan_due($1)
$f$;
-- Recreate the exact former body in a temporary owner-equivalent function.
-- No production function is replaced and no cleanup controls are touched.
DO $former$ DECLARE body text; BEGIN
 SELECT replace(prosrc,
 $new$SELECT 1 FROM swiftpress_abandoned_drafts.writes guard_write JOIN public.order_submissions guard_submission ON guard_submission.id=guard_write.submission_id WHERE guard_write.attempt_id=p_attempt_id AND guard_submission.created_at+interval '24 hours'>statement_timestamp()$new$,
 $old$SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval '24 hours'>statement_timestamp()$old$)
 INTO STRICT body FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure;
 EXECUTE 'CREATE FUNCTION pg_temp.stab267_former(p_attempt_id uuid) RETURNS timestamptz LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS '||quote_literal(body);
END $former$;
REVOKE ALL ON FUNCTION pg_temp.stab267_due(uuid),pg_temp.stab267_former(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.stab267_due(uuid),pg_temp.stab267_former(uuid) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT throws_ok($$SELECT pg_temp.stab267_former('00000000-0000-4000-8000-000000267999')$$,
 '55000','record "s" is not assigned yet','former exact predicate reproduces unassigned record failure');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267999'),NULL::timestamptz,'same unknown attempt now returns established ineligible result');
SELECT is(pg_temp.stab267_due(NULL),NULL::timestamptz,'null attempt remains ineligible');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok($$SELECT pg_temp.stab267_due('00000000-0000-4000-8000-000000267999')$$,
 '42501','Cleanup service required','no customer cleanup authority');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_abandoned_drafts.orphan_due(uuid)','EXECUTE'),'no authenticated direct EXECUTE');
SELECT ok(NOT has_function_privilege('anon','swiftpress_abandoned_drafts.orphan_due(uuid)','EXECUTE'),'no anonymous direct EXECUTE');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'service retains RPC-only boundary');
SELECT ok((SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef AND provolatile='s'
 AND prorettype='timestamptz'::regtype AND proconfig=ARRAY['search_path=pg_catalog']
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure),'protected function attributes retained');
SELECT is((SELECT md5(replace(replace(prosrc,E'\r\n',E'\n'),
 $new$SELECT 1 FROM swiftpress_abandoned_drafts.writes guard_write JOIN public.order_submissions guard_submission ON guard_submission.id=guard_write.submission_id WHERE guard_write.attempt_id=p_attempt_id AND guard_submission.created_at+interval '24 hours'>statement_timestamp()$new$,
 $old$SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval '24 hours'>statement_timestamp()$old$))
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure),
 'b8b43f53990d26d7d16b956cb943b331','entire predecessor body retained apart from deadline aliases, including all finality/order/payment/path/deadline guards');
SELECT is((SELECT jsonb_build_array(proowner,proacl,proconfig,provolatile,prosecdef,prorettype) FROM pg_proc
 WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure),
 (SELECT jsonb_build_array(proowner,proacl,proconfig,provolatile,prosecdef,prorettype) FROM stab267_metadata),'regression never changes production function metadata');
-- Synthetic proof vectors only. These do not certify a real writer or enable
-- maintenance/deletion. Prepare while the actual immutable deadline is future.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000267001','Orphan 267 synthetic','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000267010','authenticated','authenticated','orphan267@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000267010','Synthetic orphan owner','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,created_at)
 SELECT ('00000000-0000-4000-8000-00000026710'||n)::uuid,'00000000-0000-4000-8000-000000267001',
 '00000000-0000-4000-8000-000000267010',CASE WHEN n=1 THEN 'bw_print' ELSE 'photo_print' END,
 'registered','draft',clock_timestamp(),clock_timestamp()-interval '24 hours'+interval '30 seconds'
 FROM generate_series(1,3)n;
CREATE TEMP TABLE stab267_time AS SELECT clock_timestamp()-interval '1 minute' AS abandoned_at,
 (SELECT max(created_at+interval '24 hours') FROM public.order_submissions WHERE id IN
 ('00000000-0000-4000-8000-000000267101','00000000-0000-4000-8000-000000267102','00000000-0000-4000-8000-000000267103')) AS deadline;
GRANT SELECT ON stab267_time TO swiftpress_function_owner;
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(id,bucket_id,name,version,metadata)
 SELECT ('00000000-0000-4000-8000-0000002673'||lpad(n::text,2,'0'))::uuid,'order-files',
 'registered/00000000-0000-4000-8000-000000267010/00000000-0000-4000-8000-00000026710'||CASE WHEN n IN(2,3) THEN n ELSE 1 END||'/'||n||'/00000000-0000-4000-8000-0000002672'||lpad(n::text,2,'0'),
 'synthetic267-v1','{"size":7}' FROM generate_series(1,9)n;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.coordinator SET writer_model_accepted=true,identity_mapping_ready=true,
 writer_model_image_digest='sha256:'||repeat('b',64),writer_model_reference='SYNTHETIC-ORPHAN-267';
INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,
 slot_generation,writer_generation,writer_phase,state,admission_closed_at,capability_resolved_at,storage_accepted_at,writer_closed_at,
 storage_object_id,storage_version,storage_model_digest,finality_verified_at,finality_reference)
 SELECT ('00000000-0000-4000-8000-0000002672'||lpad(n::text,2,'0'))::uuid,
 ('00000000-0000-4000-8000-00000026710'||CASE WHEN n IN(2,3) THEN n ELSE 1 END)::uuid,
 CASE WHEN n=9 THEN '00000000-0000-4000-8000-000000267409'::uuid END,n,'order-files',
 'registered/00000000-0000-4000-8000-000000267010/00000000-0000-4000-8000-00000026710'||CASE WHEN n IN(2,3) THEN n ELSE 1 END||'/'||n||'/00000000-0000-4000-8000-0000002672'||lpad(n::text,2,'0'),
 'registered_direct',true,sha256('synthetic267'),gen_random_uuid(),gen_random_uuid(),
 CASE WHEN n=4 THEN 'storage_started' ELSE 'storage_accepted' END,
 CASE WHEN n IN(4,6) THEN 'uncertain' ELSE 'resolved' END,
 clock_timestamp()-interval '3 minutes',CASE WHEN n NOT IN(4,5) THEN clock_timestamp()-interval '3 minutes' END,
 CASE WHEN n<>4 THEN clock_timestamp()-interval '2 minutes' END,CASE WHEN n<>4 THEN clock_timestamp()-interval '1 minute' END,
 ('00000000-0000-4000-8000-0000002673'||lpad(n::text,2,'0'))::uuid,'synthetic267-v1',
 'sha256:'||repeat(CASE WHEN n=7 THEN 'c' ELSE 'b' END,64),
 CASE WHEN n=6 THEN clock_timestamp()-interval '4 minutes' WHEN n<>4 THEN clock_timestamp() END,
 CASE WHEN n<>4 THEN 'exclusive-writer:sha256:'||repeat('b',64)||':SYNTHETIC-ORPHAN-267' END
 FROM generate_series(1,9)n;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status)
 SELECT ('00000000-0000-4000-8000-00000026740'||n)::uuid,'00000000-0000-4000-8000-000000267101',n,
 'registered','synthetic267.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000267010/00000000-0000-4000-8000-000000267101/'||n||
 CASE WHEN n=8 THEN '/00000000-0000-4000-8000-000000267208' ELSE '' END,1,'valid'
 FROM generate_series(8,9)n;
INSERT INTO public.file_analyses(id,file_id,service_code,status)
 VALUES('00000000-0000-4000-8000-000000267509','00000000-0000-4000-8000-000000267409','bw_print','queued');
INSERT INTO public.orders(order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,confirmed_at,processing_started_at,ready_at,completed_at)
 SELECT 'SYNTHETIC-ORPHAN267-'||n,('00000000-0000-4000-8000-00000026710'||n)::uuid,
 '00000000-0000-4000-8000-000000267001','00000000-0000-4000-8000-000000267010','photo_print','registered',
 CASE WHEN n=2 THEN 'confirmed'::public.order_status ELSE 'completed'::public.order_status END,'standard',1,'{}','Synthetic',
 clock_timestamp(),CASE WHEN n=3 THEN clock_timestamp() END,CASE WHEN n=3 THEN clock_timestamp() END,CASE WHEN n=3 THEN clock_timestamp() END
 FROM generate_series(2,3)n;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
-- The canonical submission trigger already created these synthetic sessions.
UPDATE swiftpress_abandoned_drafts.sessions s SET disconnect_after=t.abandoned_at,
 automatic_armed=false,abandoned_at=t.abandoned_at,cause='leave'
 FROM stab267_time t WHERE s.customer_id='00000000-0000-4000-8000-000000267010'
 AND s.submission_id IN('00000000-0000-4000-8000-000000267101','00000000-0000-4000-8000-000000267102','00000000-0000-4000-8000-000000267103');
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
UPDATE public.order_submissions SET status='expired' WHERE id IN
 ('00000000-0000-4000-8000-000000267101','00000000-0000-4000-8000-000000267102','00000000-0000-4000-8000-000000267103');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267201'),NULL::timestamptz,'absolute 24-hour deadline excludes a fully finalized orphan before the real deadline');
SELECT pg_sleep(greatest(0,extract(epoch FROM (SELECT deadline FROM stab267_time)-clock_timestamp()))+0.1);
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267201'),(SELECT abandoned_at FROM stab267_time),'positive finalized orphan returns its exact established due timestamp after the real deadline');
SELECT throws_ok($$SELECT pg_temp.stab267_former('00000000-0000-4000-8000-000000267201')$$,'55000','record "s" is not assigned yet','same positive vector reproduces the exact predecessor defect');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267202'),NULL::timestamptz,'confirmed order protects its finalized orphan');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267203'),NULL::timestamptz,'completed order protects its finalized orphan');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267204'),NULL::timestamptz,'uncertain admitted writer has no physical finality');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267205'),NULL::timestamptz,'unresolved capability prevents eligibility');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267206'),NULL::timestamptz,'finality older than admission closure is ineligible');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267207'),NULL::timestamptz,'stale storage model cannot establish accepted finality');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267208'),NULL::timestamptz,'an existing canonical file reference protects the object');
SELECT is(pg_temp.stab267_due('00000000-0000-4000-8000-000000267209'),NULL::timestamptz,'queued analysis protects its logical file');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.orphan_due('00000000-0000-4000-8000-000000267201')$$,'42501',NULL,'real customer role cannot directly invoke orphan eligibility');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.orphan_due('00000000-0000-4000-8000-000000267201')$$,'42501',NULL,'real anonymous role cannot directly invoke orphan eligibility');
RESET ROLE;
SELECT is((SELECT jsonb_build_array(proowner,proacl,proconfig,provolatile,prosecdef,prorettype) FROM pg_proc
 WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure),
 (SELECT jsonb_build_array(proowner,proacl,proconfig,provolatile,prosecdef,prorettype) FROM stab267_metadata),'all positive and protected cases preserve exact function metadata');
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'synthetic finality vectors never enable physical cleanup');
SELECT * FROM finish();
ROLLBACK;
