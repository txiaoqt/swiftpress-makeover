BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions; SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025801'||n)::uuid,'authenticated','authenticated','backend-258-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000258112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
CREATE TEMP TABLE backend258_branch(branch uuid);
GRANT SELECT,INSERT ON backend258_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend258_branch SELECT public.create_branch_with_invited_admin('Backend 258 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000258013','Synthetic branch admin','00000000-0000-4000-8000-000000258112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258211',action)
 FROM backend258_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258212','login') FROM backend258_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000258010','authenticated','authenticated','backend258@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend258_branch);


CREATE TEMP TABLE cancel264(service text PRIMARY KEY,sid uuid,fid uuid);
GRANT SELECT,INSERT,UPDATE ON cancel264 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO cancel264 SELECT service,public.create_registered_customer_submission((SELECT branch FROM backend258_branch),service),NULL FROM unnest(ARRAY['bw_print','colored_print','book_binding','photo_print','tarpaulin_printing'])service;
SELECT lives_ok($$SELECT public.admit_registered_draft_write((SELECT sid FROM cancel264 WHERE service='photo_print'),'registered/00000000-0000-4000-8000-000000258010/'||(SELECT sid FROM cancel264 WHERE service='photo_print')||'/2')$$,'historical signed capability admission recorded before cancellation');
RESET ROLE;
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'order-files','registered/00000000-0000-4000-8000-000000258010/'||sid||'/1','00000000-0000-4000-8000-000000258010',jsonb_build_object('size',2048,'mimetype',CASE WHEN service='photo_print' THEN 'image/jpeg' WHEN service='tarpaulin_printing' THEN 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ELSE 'application/pdf' END) FROM cancel264;
SET LOCAL ROLE authenticated;
UPDATE cancel264 SET fid=public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000258010/'||sid||'/1',CASE WHEN service='photo_print' THEN 'synthetic264.jpg' WHEN service='tarpaulin_printing' THEN 'synthetic264.docx' ELSE 'synthetic264.pdf' END);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
UPDATE public.order_files SET validation_status='valid',page_count=1 WHERE submission_id IN(SELECT sid FROM cancel264 WHERE service<>'tarpaulin_printing');
INSERT INTO public.file_analyses(file_id,service_code,status) SELECT fid,service,'queued' FROM cancel264 WHERE service IN('bw_print','colored_print','book_binding');
UPDATE public.file_analyses SET status='processing',engine_version='synthetic264',started_at=now(),worker_id='synthetic264',lease_expires_at=now()+interval '120 seconds',attempt_count=1 WHERE file_id=(SELECT fid FROM cancel264 WHERE service='book_binding');
-- Synthetic completed analyzer and DOCX preview output, before cancellation.
UPDATE public.file_analyses SET status='completed',engine_version='synthetic264-completed',started_at=now(),completed_at=now(),total_pages=1 WHERE file_id=(SELECT fid FROM cancel264 WHERE service='bw_print');
INSERT INTO storage.objects(bucket_id,name,metadata) SELECT 'order-files','validation-previews/registered/'||sid||'/'||fid||'.pdf','{"size":1024,"mimetype":"application/pdf"}' FROM cancel264 WHERE service='tarpaulin_printing';
UPDATE public.order_files f SET preview_bucket='order-files',preview_object_path='validation-previews/registered/'||c.sid||'/'||c.fid||'.pdf',preview_generated_at=now(),validation_status='valid',page_count=1 FROM cancel264 c WHERE c.fid=f.id AND c.service='tarpaulin_printing';
CREATE TEMP TABLE cancel264_writers AS SELECT md5(jsonb_agg(to_jsonb(w) ORDER BY attempt_id)::text) digest FROM swiftpress_abandoned_drafts.writes w;
CREATE TEMP TABLE cancel264_analyses AS SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY id)::text) digest FROM public.file_analyses a;
CREATE TEMP TABLE cancel264_files AS SELECT id,to_jsonb(f)-ARRAY['deleted_at','deletion_reason','updated_at'] metadata FROM public.order_files f;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.request_registered_customer_active_order_cancellation(sid)->>'status','accepted','accepts service cancellation: '||service) FROM cancel264;
SELECT is(public.request_registered_customer_active_order_cancellation(sid)->>'status','already_canceled','idempotent cancellation: '||service) FROM cancel264;
SELECT throws_ok(format('SELECT public.admit_registered_draft_write(%L::uuid,%L)',sid,'registered/00000000-0000-4000-8000-000000258010/'||sid||'/2'),'55000',NULL,'late upload admission rejected: '||service) FROM cancel264;
RESET ROLE;
SELECT is((SELECT count(*) FROM swiftpress_abandoned_drafts.sessions WHERE submission_id IN(SELECT sid FROM cancel264) AND abandoned_at IS NOT NULL AND cause='leave'),5::bigint,'one durable auditable cancellation per submission');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT is(public.finalize_registered_customer_cancellation_retention(sid)->>'physical_deleted','false','no physical-deletion claim: '||service) FROM cancel264;
SELECT is(public.finalize_registered_customer_cancellation_retention(sid)->>'logical_closed','true','repeat logical closure: '||service) FROM cancel264;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id IN(SELECT sid FROM cancel264) AND deleted_at IS NOT NULL AND deletion_reason='active_order_canceled'),5::bigint,'all logical records remain stored');
SELECT ok(NOT EXISTS(SELECT 1 FROM cancel264_files b JOIN public.order_files f USING(id) WHERE b.metadata IS DISTINCT FROM to_jsonb(f)-ARRAY['deleted_at','deletion_reason','updated_at']),'all pointer, generation, validation and deadline metadata retained exactly');
SELECT is((SELECT md5(jsonb_agg(to_jsonb(a) ORDER BY id)::text) FROM public.file_analyses a),(SELECT digest FROM cancel264_analyses),'queued, processing and completed analysis evidence unchanged');
SELECT throws_ok($$UPDATE public.order_files SET validation_status='invalid' WHERE id=(SELECT fid FROM cancel264 WHERE service='tarpaulin_printing')$$,'55000',NULL,'late validation cannot write through logical tombstone');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='order-files'),6::bigint,'all physical objects retained');
SELECT ok((SELECT bool_and(expires_at=created_at+interval '24 hours') FROM public.order_submissions WHERE id IN(SELECT sid FROM cancel264)),'cancellation never shortens or refreshes absolute deadline');
SELECT ok((SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control),'physical cleanup stays disabled');
SELECT ok(NOT has_function_privilege('authenticated','public.finalize_registered_customer_cancellation_retention(uuid)','EXECUTE'),'browser cannot invoke service closure');
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'no cleanup claim while disabled');

-- No-upload cancellation works across all five identities as well.
CREATE TEMP TABLE cancel264_empty(service text,sid uuid); GRANT SELECT,INSERT ON cancel264_empty TO authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);SET LOCAL ROLE authenticated;
INSERT INTO cancel264_empty SELECT service,public.create_registered_customer_submission((SELECT branch FROM backend258_branch),service) FROM unnest(ARRAY['bw_print','colored_print','book_binding','photo_print','tarpaulin_printing'])service;
SELECT is(public.request_registered_customer_active_order_cancellation(sid)->>'status','accepted','before-upload cancellation: '||service) FROM cancel264_empty;
RESET ROLE;
CREATE TEMP TABLE cancel264_protected(kind text,sid uuid); GRANT SELECT,INSERT ON cancel264_protected TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO cancel264_protected SELECT kind,public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'photo_print') FROM unnest(ARRAY['locked','active','completed'])kind;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
UPDATE public.order_submissions SET configuration_locked_at=now() WHERE id=(SELECT sid FROM cancel264_protected WHERE kind='locked');
INSERT INTO public.orders(order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
SELECT 'SYNTHETIC-CANCEL264-'||sid,sid,(SELECT branch FROM backend258_branch),'00000000-0000-4000-8000-000000258010','photo_print','registered',CASE WHEN kind='active' THEN 'confirmed'::public.order_status ELSE 'completed'::public.order_status END,'standard',1,'{}','Synthetic',now()-interval '3 hours',now()-interval '2 hours',CASE WHEN kind='completed' THEN now()-interval '110 minutes' END,CASE WHEN kind='completed' THEN now()-interval '100 minutes' END,CASE WHEN kind='completed' THEN now() END FROM cancel264_protected WHERE kind IN('active','completed');
CREATE TEMP TABLE cancel264_order_snapshot AS SELECT md5(jsonb_agg(to_jsonb(o) ORDER BY id)::text) digest FROM public.orders o;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);SET LOCAL ROLE authenticated;
SELECT is(public.request_registered_customer_active_order_cancellation(sid)->>'status','protected','cannot cancel protected state: '||kind) FROM cancel264_protected;
RESET ROLE;
SELECT is((SELECT md5(jsonb_agg(to_jsonb(o) ORDER BY id)::text) FROM public.orders o),(SELECT digest FROM cancel264_order_snapshot),'active and completed order records remain byte-identical');
SELECT throws_ok($$UPDATE public.order_files SET original_object_path=original_object_path||'/replacement' WHERE id=(SELECT fid FROM cancel264 WHERE service='photo_print')$$,'55000',NULL,'logical closure exception cannot rewrite an object path');
SELECT throws_ok($$UPDATE public.order_files SET retention_delete_at=now() WHERE id=(SELECT fid FROM cancel264 WHERE service='photo_print')$$,'55000',NULL,'logical closure exception cannot change a file deadline');

-- Actual existing owned-worker release remains usable after cancellation.
CREATE TEMP TABLE cancel264_release AS SELECT id FROM public.file_analyses WHERE file_id=(SELECT fid FROM cancel264 WHERE service='book_binding');
GRANT SELECT ON cancel264_release TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt((SELECT id FROM cancel264_release),'wrong-worker')->>'released','false','wrong worker cannot retire owned analysis');
SELECT is(public.release_registered_customer_file_analysis_attempt((SELECT id FROM cancel264_release),'synthetic264')->>'released','true','correct owned worker can retire canceled analysis');
RESET ROLE;
SELECT ok((SELECT status='failed' AND error_code='canceled' AND total_pages IS NULL AND summary='{}'::jsonb AND worker_id IS NULL AND lease_expires_at IS NULL FROM public.file_analyses WHERE id=(SELECT id FROM cancel264_release)),'canonical terminal trigger clears lease ownership without publishing results');
SELECT is((SELECT md5(jsonb_agg(to_jsonb(w) ORDER BY attempt_id)::text) FROM swiftpress_abandoned_drafts.writes w),(SELECT digest FROM cancel264_writers),'historical signed capability and unresolved writer evidence remain unchanged');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='order-files'),6::bigint,'worker retirement never removes physical objects');

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-4000-8000-000000264011','authenticated','authenticated','cancel-foreign264@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000264011','Synthetic other customer','customer',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000264011"}',true); SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_registered_customer_active_order_cancellation((SELECT sid FROM cancel264 WHERE service='photo_print'))$$,'42501',NULL,'foreign Customer cannot enumerate or repeat another cancellation');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true); SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_registered_customer_active_order_cancellation((SELECT sid FROM cancel264 WHERE service='photo_print'))$$,'42501',NULL,'Super Admin cannot impersonate owning Customer cancellation');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258013"}',true); SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_registered_customer_active_order_cancellation((SELECT sid FROM cancel264 WHERE service='photo_print'))$$,'42501',NULL,'Branch Admin cannot impersonate owning Customer cancellation');
RESET ROLE;

-- A retained canceled pointer must still participate in shared-owner exclusion.
CREATE TEMP TABLE cancel264_shared(sid uuid);GRANT SELECT,INSERT ON cancel264_shared TO authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);SET LOCAL ROLE authenticated;
INSERT INTO cancel264_shared SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'photo_print');RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,preview_bucket,preview_object_path,validation_status)
SELECT (SELECT sid FROM cancel264_shared),1,'registered','synthetic-shared264.jpg','image/jpeg','jpg',2048,'order-files','registered/00000000-0000-4000-8000-000000258010/'||(SELECT sid FROM cancel264_shared)||'/1','order-files',original_object_path,'pending' FROM public.order_files WHERE id=(SELECT fid FROM cancel264 WHERE service='photo_print');
CREATE TEMP TABLE cancel264_classification(path text,result jsonb);
INSERT INTO cancel264_classification(path) SELECT original_object_path FROM public.order_files WHERE id=(SELECT fid FROM cancel264 WHERE service='photo_print');
GRANT SELECT,UPDATE ON cancel264_classification TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE cancel264_classification SET result=swiftpress_file_retention.classify(path);
RESET ROLE;REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT is((SELECT result->>'reason' FROM cancel264_classification),'unknown_or_shared_owner','retained canceled reference still blocks shared-object deletion');
SELECT is((SELECT count(*) FROM public.order_files WHERE original_object_path=(SELECT path FROM cancel264_classification) OR preview_object_path=(SELECT path FROM cancel264_classification)),2::bigint,'both shared ownership records survive');
SELECT ok((SELECT deleted_at IS NULL FROM public.order_files WHERE submission_id=(SELECT sid FROM cancel264_shared)),'other active shared reference remains available');
SELECT * FROM finish();ROLLBACK;


