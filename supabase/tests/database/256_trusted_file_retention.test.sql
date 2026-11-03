-- Explicit disposable-local context only. Synthetic data rolls back; no
-- Storage DELETE, real provider call, trigger disabling, or hosted target.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- The focused replay supplies this row before installing the migration.
-- Ordinary post-install Test 256 runs omit this migration-phase-only assertion.
SELECT isnt(f.retention_delete_at,o.completed_at+interval '1 hour','installation defers historical deadlines to authenticated service backfill')
 FROM public.order_files f JOIN public.orders o ON o.submission_id=f.submission_id
 WHERE f.id='00000000-0000-4000-8000-000000256604';
CREATE TEMP TABLE retention256_fixture(label text PRIMARY KEY,submission_id uuid,order_id uuid,path text);
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.retention256_classify(p_path text) RETURNS jsonb
 LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_file_retention.classify(p_path)
$f$;
REVOKE ALL ON FUNCTION pg_temp.retention256_classify(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.retention256_classify(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

SELECT ok(NOT has_function_privilege('authenticated','public.claim_file_retention_cleanup()','EXECUTE'),'customer cannot claim deletion');
SELECT ok(NOT has_function_privilege('anon','public.dispatch_file_retention_cleanup(uuid)','EXECUTE'),'anonymous cannot dispatch');
SELECT ok(has_function_privilege('service_role','public.claim_file_retention_cleanup()','EXECUTE'),'service can claim through protected contract');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_file_retention','USAGE'),'service cannot directly mutate private controls or evidence');
SELECT ok(NOT has_function_privilege('authenticated','public.coordinate_file_retention(integer)','EXECUTE'),'customer cannot expire other drafts');
SELECT ok(NOT has_function_privilege('service_role','public.guard_absolute_draft_deadline()','EXECUTE'),'trigger authority has no direct service grant');
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'new destructive cohort is disabled after installation');
SELECT is(public.inspect_file_retention(NULL,1)->>'authorizes_deletion','false','inventory never grants deletion authority');
SELECT throws_ok($$SELECT public.inspect_file_retention(NULL,21)$$,'22023','Invalid inventory bound','inventory is bounded');
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/not-an-order/not-a-revision.pdf')->>'deletion_ready','false','malformed revision cannot authorize deletion');

-- Establish a real synthetic active branch through the current onboarding contract.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025601'||n)::uuid,'authenticated','authenticated','retention-staff-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000256112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now()
 FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000256012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000256012"}',true);
CREATE TEMP TABLE retention256_branch(branch uuid);
GRANT SELECT,INSERT ON retention256_branch TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO retention256_branch SELECT public.create_branch_with_invited_admin('Retention 256 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000256013','Synthetic branch admin','00000000-0000-4000-8000-000000256112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000256013',branch,
 '00000000-0000-4000-8000-000000256112','00000000-0000-4000-8000-000000256211',action)
 FROM retention256_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000256013',branch,
 '00000000-0000-4000-8000-000000256112','00000000-0000-4000-8000-000000256212','login') FROM retention256_branch;
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,
 '{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
 WHERE id=(SELECT branch FROM retention256_branch);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000256010','authenticated','authenticated','retention256@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000256010','Synthetic retention customer','customer',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,submission_expires_at)
 VALUES('00000000-0000-4000-8000-000000256011',(SELECT branch FROM retention256_branch),'synthetic-retention-token',now()+interval '1 hour');
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,created_at)
 VALUES('00000000-0000-4000-8000-000000256101',(SELECT branch FROM retention256_branch),'00000000-0000-4000-8000-000000256010',NULL,'bw_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000256102',(SELECT branch FROM retention256_branch),'00000000-0000-4000-8000-000000256010',NULL,'bw_print','registered','draft',now()-interval '24 hours'),
 ('00000000-0000-4000-8000-000000256103',(SELECT branch FROM retention256_branch),NULL,'00000000-0000-4000-8000-000000256011','bw_print','walk_in','draft',now()-interval '25 hours');
SELECT is((SELECT expires_at=created_at+interval '24 hours' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000256101'),true,'deadline is creation plus 24 hours');
SELECT lives_ok($$UPDATE public.order_submissions SET quantity=2 WHERE id='00000000-0000-4000-8000-000000256101'$$,'young draft remains writable');
SELECT throws_ok($$UPDATE public.order_submissions SET quantity=2 WHERE id='00000000-0000-4000-8000-000000256102'$$,'55000','This order setup has expired','24-hour boundary rejects Registered continuation before sweep');
SELECT throws_ok($$UPDATE public.order_submissions SET quantity=2 WHERE id='00000000-0000-4000-8000-000000256103'$$,'55000','This order setup has expired','expired Guest draft is fenced even with open session');
SELECT throws_ok($$UPDATE public.order_submissions SET created_at=now()+interval '1 day' WHERE id='00000000-0000-4000-8000-000000256101'$$,'55000','Draft creation time is immutable','refresh cannot move authoritative creation');
UPDATE public.order_submissions SET expires_at=now()+interval '7 days' WHERE id='00000000-0000-4000-8000-000000256101';
SELECT is((SELECT expires_at=created_at+interval '24 hours' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000256101'),true,'continuation cannot extend deadline');
SELECT throws_ok($$INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 VALUES('00000000-0000-4000-8000-000000256102',1,'registered','synthetic.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256102/1')$$,
 '55000','This order setup has expired','late upload registration is rejected');

-- The same immutable completion rule covers every actual service, without
-- replacing release routines or touching their financial/inventory behavior.
CREATE FUNCTION pg_temp.retention256_order(p_label text,p_service text,p_status public.order_status,p_completed timestamptz DEFAULT NULL)
 RETURNS void LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); oid uuid:=gen_random_uuid(); fid uuid:=gen_random_uuid(); path text; snapshot jsonb:='{}';
BEGIN
 path:='registered/00000000-0000-4000-8000-000000256010/'||sid::text||'/1';
 INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,created_at)
  VALUES(sid,(SELECT branch FROM retention256_branch),CASE WHEN p_status<>'pending' THEN '00000000-0000-4000-8000-000000256010'::uuid END,
   CASE WHEN p_status='pending' THEN '00000000-0000-4000-8000-000000256011'::uuid END,p_service,
   CASE WHEN p_status='pending' THEN 'walk_in'::public.order_type ELSE 'registered'::public.order_type END,'draft',CASE WHEN p_status='completed' THEN now() ELSE clock_timestamp()-interval '24 hours'+interval '5 seconds' END);
 IF p_status='completed' THEN
 INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
  VALUES(fid,sid,1,'registered','synthetic.pdf','application/pdf','pdf',7,'order-files',path);
 END IF;
 -- Minimal accepted historical snapshots, exercising the actual guards.
 IF p_service='bw_print' THEN
  snapshot:=jsonb_build_object('version',4,'service_code','bw_print','algorithm_version','bw-printable-visual-v8',
   'copies',1,'total_pages_per_copy',1,'files',jsonb_build_array(jsonb_build_object('file_id',fid)),'finishing_items','[]'::jsonb,
   'locked_at',clock_timestamp(),'locked_total_amount','1.00','page_analyses',jsonb_build_array(jsonb_build_object(
    'file_id',fid,'page_number',1,'black_coverage_pct',10,'tier_code','bw_minimum',
    'analysis_payload',jsonb_build_object('algorithm_version','bw-printable-visual-v8','is_blank',false))));
 ELSIF p_service='colored_print' THEN
  snapshot:=jsonb_build_object('version',4,'service_code','colored_print','algorithm_version','colored-printable-color-v4',
   'copies',1,'branch_id',(SELECT branch FROM retention256_branch),'locked_at',clock_timestamp(),'locked_total_amount','1.00',
   'source_pages_per_copy',1,'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',0,'monochrome_pages_per_copy',1,
   'scanned_pages_per_copy',0,'actual_color_pages_per_copy',0,'subtotal_amount',1,'finishing_amount',0,'total_amount',1,
   'files',jsonb_build_array(jsonb_build_object('file_id',fid,'canonical_artifact_contract',1,'canonical_mime_type','application/pdf',
    'canonical_page_count',1,'canonical_sha256_hex',repeat('a',64),'canonical_object_identity_sha256',repeat('b',64))),
   'finishing_items','[]'::jsonb,'page_analyses',jsonb_build_array(jsonb_build_object('analysis_payload',
    jsonb_build_object('algorithm_version','colored-printable-color-v4','page_classification','MONOCHROME'))));
 END IF;
 IF p_service IN ('bw_print','colored_print') THEN
  UPDATE public.order_files SET canonical_sha256_hex=repeat('a',64),page_count=1 WHERE id=fid;
  snapshot:=jsonb_set(snapshot,'{files}',jsonb_build_array(jsonb_build_object('file_id',fid,
   'canonical_artifact_contract',1,'canonical_mime_type','application/pdf','canonical_page_count',1,
   'canonical_sha256_hex',repeat('a',64),'canonical_object_identity_sha256',
   encode(extensions.digest(convert_to('order-files','UTF8')||decode('00','hex')||convert_to(path,'UTF8'),'sha256'),'hex'))));
  UPDATE public.order_submissions SET configuration_locked_at=clock_timestamp(),subtotal_amount=1,total_amount=1,total_pages=1,calculation_snapshot=snapshot WHERE id=sid;
 END IF;
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,
  total_amount,total_pages,pricing_snapshot,service_display_name_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
  VALUES(oid,'SYNTHETIC-256-'||oid::text,sid,(SELECT branch FROM retention256_branch),CASE WHEN p_status<>'pending' THEN '00000000-0000-4000-8000-000000256010'::uuid END,
   CASE WHEN p_status='pending' THEN '00000000-0000-4000-8000-000000256011'::uuid END,p_service,
   CASE WHEN p_status='pending' THEN 'walk_in'::public.order_type ELSE 'registered'::public.order_type END,p_status,
   CASE WHEN p_service='tarpaulin_printing' THEN 'tarpaulin'::public.queue_lane ELSE 'standard'::public.queue_lane END,1,
   CASE WHEN p_service IN ('bw_print','colored_print') THEN 1 END,snapshot,'Synthetic',now()-interval '3 hours',
   CASE WHEN p_status<>'pending' THEN now()-interval '2 hours' END,
   CASE WHEN p_status IN ('processing','ready_for_claiming','completed') THEN now()-interval '110 minutes' END,
   CASE WHEN p_status IN ('ready_for_claiming','completed') THEN now()-interval '100 minutes' END,p_completed);
 IF p_status<>'completed' THEN
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
   VALUES(fid,sid,1,'registered','synthetic.pdf','application/pdf','pdf',7,'order-files',path);
 END IF;
 INSERT INTO retention256_fixture VALUES(p_label,sid,oid,path);
END $f$;
SELECT pg_temp.retention256_order(status,CASE WHEN status='pending' THEN 'photo_print' ELSE 'tarpaulin_printing' END,status::public.order_status)
 FROM unnest(ARRAY['pending','confirmed','processing','ready_for_claiming']) status;
SELECT pg_sleep(5.1);
SELECT is(pg_temp.retention256_classify(path)->>'classification','protected_order',label||' actual order remains protected beyond the draft deadline')
 FROM retention256_fixture ORDER BY label;
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/'||order_id::text||'/00000000-0000-4000-8000-000000256999.pdf')->>'classification',
 'protected_order','historical revision without pointer is protected: '||label) FROM retention256_fixture WHERE label<>'pending' ORDER BY label;
SELECT pg_temp.retention256_order('inside-hour','tarpaulin_printing','completed',now()-interval '59 minutes');
SELECT is(pg_temp.retention256_classify(path)->>'classification','completed_retained','completed file is retained before one hour') FROM retention256_fixture WHERE label='inside-hour';
SELECT pg_temp.retention256_order(code,code,'completed',now()-interval '1 hour')
 FROM unnest(ARRAY['bw_print','colored_print','book_binding','photo_print','tarpaulin_printing']) code;
SELECT is(pg_temp.retention256_classify(path)->>'classification','completed_due','exact one-hour deadline reached: '||label)
 FROM retention256_fixture WHERE label IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing');
-- Mimic the final 30-day assignment in protected releases. The file trigger
-- must supersede it without rewriting any release function.
UPDATE public.order_files f SET retention_delete_at=now()+interval '30 days'
 FROM retention256_fixture x WHERE f.submission_id=x.submission_id;
SELECT is(f.retention_delete_at,o.completed_at+interval '1 hour','one-hour deadline wins over 30 days: '||x.label)
 FROM retention256_fixture x JOIN public.orders o ON o.id=x.order_id JOIN public.order_files f ON f.submission_id=x.submission_id
 WHERE o.status='completed';
SELECT is(pg_temp.retention256_classify(path)->>'deletion_ready','false','missing validation/writer finality blocks irreversible deletion')
 FROM retention256_fixture WHERE label='bw_print';
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/'||order_id::text||'/00000000-0000-4000-8000-000000256999.pdf')->>'classification',
 'completed_due','superseded revision shares actual order deadline') FROM retention256_fixture WHERE label='tarpaulin_printing';
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/'||order_id::text||'/00000000-0000-4000-8000-000000256999.pdf')->>'deletion_ready',
 'false','revision with no finality ledger stays in review') FROM retention256_fixture WHERE label='tarpaulin_printing';
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/00000000-0000-4000-8000-000000256998/00000000-0000-4000-8000-000000256999.pdf')->>'deletion_ready',
 'false','wrong order namespace has no deletion authority');

-- Preserve a shared reference from another, younger draft.
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,preview_bucket,preview_object_path)
 SELECT '00000000-0000-4000-8000-000000256101',1,'registered','synthetic-shared.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256101/1','order-files',path
 FROM retention256_fixture WHERE label='bw_print';
SELECT is(pg_temp.retention256_classify(path)->>'reason','unknown_or_shared_owner','shared protected reference blocks completed-object deletion')
 FROM retention256_fixture WHERE label='bw_print';

-- A single short wait tests real database time crossing the immutable deadline.
-- No clock substitution, backdating UPDATE, or disabled security trigger.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,created_at,subtotal_amount,total_amount)
 SELECT ('00000000-0000-4000-8000-00000025620'||n)::uuid,(SELECT branch FROM retention256_branch),
 '00000000-0000-4000-8000-000000256010','photo_print','registered','draft',clock_timestamp()-interval '24 hours'+interval '5 seconds',1,1
 FROM generate_series(1,4) n;
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 SELECT ('00000000-0000-4000-8000-00000025620'||n)::uuid,1,'registered','synthetic-payment.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-00000025620'||n||'/1' FROM generate_series(1,4) n;
UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=clock_timestamp(),calculation_snapshot='{"locked_total_amount":"1.00"}'
 WHERE id IN ('00000000-0000-4000-8000-000000256201','00000000-0000-4000-8000-000000256202','00000000-0000-4000-8000-000000256203','00000000-0000-4000-8000-000000256204');
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,paid_at,failed_at,metadata)
 SELECT ('00000000-0000-4000-8000-00000025630'||n)::uuid,('00000000-0000-4000-8000-00000025620'||n)::uuid,
 (SELECT branch FROM retention256_branch),'gcash_online',CASE WHEN n=1 THEN 'pending'::public.payment_status WHEN n=2 THEN 'successful'::public.payment_status ELSE 'failed'::public.payment_status END,
 1,'paymongo','cs_Retention256'||n,'SYNTHETIC-RETENTION-256-'||n,CASE WHEN n=2 THEN clock_timestamp() END,CASE WHEN n>2 THEN clock_timestamp() END,CASE WHEN n=4 THEN jsonb_build_object('noncollectible_resolution_reference','SYNTHETIC-256-RESOLVED','noncollectible_resolved_by','SYNTHETIC','noncollectible_resolved_at',clock_timestamp()) ELSE '{}'::jsonb END FROM generate_series(1,4) n;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,created_at)
 VALUES('00000000-0000-4000-8000-000000256702',(SELECT branch FROM retention256_branch),'00000000-0000-4000-8000-000000256010',
 'book_binding','registered',clock_timestamp()-interval '24 hours'+interval '5 seconds');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count)
 VALUES('00000000-0000-4000-8000-000000256703','00000000-0000-4000-8000-000000256702',1,'registered','worker.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256702/1','valid',1);
INSERT INTO public.file_analyses(id,file_id,service_code,status,worker_id,lease_expires_at)
 VALUES('00000000-0000-4000-8000-000000256701','00000000-0000-4000-8000-000000256703','book_binding','processing','synthetic-retention-256',clock_timestamp()+interval '10 minutes');
SELECT pg_sleep(5.1);
SELECT is(pg_temp.retention256_classify('registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-00000025620'||n||'/1')->>'classification',
 CASE WHEN n=4 THEN 'expired_draft' ELSE 'payment_review' END,'payment finality classification: '||n) FROM generate_series(1,4) n;
SELECT is(pg_temp.retention256_classify('registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-00000025620'||n||'/1')->>'deletion_ready',
 'false','payment uncertainty never authorizes physical destruction: '||n) FROM generate_series(1,4) n;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000256010"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000256201')$$,
 '55000','This order setup has expired','expiry also rejects reuse of an existing pending payment');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);

-- Current Manual-origin fixture uses the existing protected writer role and attribution.
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000256013',
 'session_id','00000000-0000-4000-8000-000000256212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000256013'))::text,true);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT INSERT(created_at) ON public.order_submissions TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
INSERT INTO public.order_submissions(id,branch_id,service_code,order_type,origin,initiating_branch_admin_id,creation_request_id,branch_locked_at,created_at)
 VALUES('00000000-0000-4000-8000-000000256501',public.current_branch_id(),'photo_print','walk_in','staff_initiated',
 '00000000-0000-4000-8000-000000256013',gen_random_uuid(),now()-interval '25 hours',now()-interval '25 hours');
RESET ROLE;
REVOKE INSERT(created_at) ON public.order_submissions FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT throws_ok($$UPDATE public.order_submissions SET quantity=2 WHERE id='00000000-0000-4000-8000-000000256501'$$,
 '55000','This order setup has expired','Manual draft continuation observes absolute deadline');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
-- Synthetic local activation enables expiration only, never deletion.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_file_retention.control SET maintenance_enabled=true WHERE singleton;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT lives_ok($$SELECT public.coordinate_file_retention(10)$$,'bounded absolute expiry sweep runs');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000256102'),'expired','Registered draft expires without abandonment record');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000256103'),'expired','Guest unconverted draft expires independently');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000256501'),'expired','approved System authority expires Manual without weakening service policy');
SELECT is((SELECT status::text FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000256011'),'open','expiry does not sanitize unrelated Guest session workflows');
SELECT lives_ok($$SELECT public.coordinate_file_retention(10)$$,'expiration retry is idempotent');
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'maintenance never activates physical cleanup');
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000256701','synthetic-retention-256')->>'released','true',
 'existing worker release can record cancellation after absolute expiry');
SELECT is((SELECT status::text FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000256701'),'failed','terminal cancellation closes the existing analysis');
SELECT throws_ok($$UPDATE public.file_analyses SET status='queued' WHERE id='00000000-0000-4000-8000-000000256701'$$,
 '55000','This order setup has expired','cancellation receipt does not permit analysis restart');
SELECT lives_ok($$UPDATE public.payments SET status='successful',paid_at=clock_timestamp() WHERE id='00000000-0000-4000-8000-000000256301'$$,
 'expiry guard preserves existing financial outcome recording');
SELECT throws_ok($$INSERT INTO public.orders(order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,service_display_name_snapshot,confirmed_at)
 VALUES('SYNTHETIC-LATE-256','00000000-0000-4000-8000-000000256201',(SELECT branch FROM retention256_branch),
 '00000000-0000-4000-8000-000000256010','photo_print','registered','confirmed','standard',1,'Synthetic',now())$$,
 '55000','This order setup has expired','expired submission cannot convert through a late order INSERT');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_paymongo_payment('00000000-0000-4000-8000-000000256301','cs_Retention2561',
 'pay_Retention256late',100,clock_timestamp(),'SYNTHETIC-RETENTION-256-LATE',false)$$,'existing trusted late-receipt mechanism remains available after expiration');
RESET ROLE;
-- SQL protocol qualification only: synthetic managed receipt/catalog doubles.
-- These records do not assert acceptance of any real provider writer model.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000256401',(SELECT branch FROM retention256_branch),
 '00000000-0000-4000-8000-000000256010','tarpaulin_printing','registered','draft');
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(id,bucket_id,name,version,metadata) VALUES('00000000-0000-4000-8000-000000256402','order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256401/1/00000000-0000-4000-8000-000000256403','retention-test-v1','{"size":7}');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.coordinator SET writer_model_accepted=true,identity_mapping_ready=true,
 writer_model_image_digest='sha256:'||repeat('b',64),writer_model_reference='SYNTHETIC-RETENTION-256';
INSERT INTO swiftpress_abandoned_draft_discovery.discovered_objects(path,object_id,storage_version,bytes,last_run,classification)
 VALUES('registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256401/1/00000000-0000-4000-8000-000000256403',
 '00000000-0000-4000-8000-000000256402','retention-test-v1',7,gen_random_uuid(),'registered');
INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,
 slot_generation,writer_generation,writer_phase,state,admission_closed_at,capability_resolved_at,storage_accepted_at,writer_closed_at,
 storage_object_id,storage_version,storage_model_digest,finality_verified_at,finality_reference)
 VALUES('00000000-0000-4000-8000-000000256403','00000000-0000-4000-8000-000000256401',1,'order-files',
 'registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256401/1/00000000-0000-4000-8000-000000256403',
 'registered_direct',true,sha256('synthetic'),gen_random_uuid(),gen_random_uuid(),'storage_accepted','resolved',now()-interval '3 minutes',
 now()-interval '3 minutes',now()-interval '2 minutes',now()-interval '1 minute','00000000-0000-4000-8000-000000256402','retention-test-v1',
 'sha256:'||repeat('b',64),now(),'exclusive-writer:sha256:'||repeat('b',64)||':SYNTHETIC-RETENTION-256');
UPDATE swiftpress_file_retention.control SET deletion_enabled=true WHERE singleton;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,
 pricing_snapshot,service_display_name_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
 VALUES('00000000-0000-4000-8000-000000256404','SYNTHETIC-RETENTION-256-CLAIM','00000000-0000-4000-8000-000000256401',
 (SELECT branch FROM retention256_branch),'00000000-0000-4000-8000-000000256010','tarpaulin_printing','registered','completed','tarpaulin',1,'{"tarpaulin_configuration":{"layout_design":true}}','Synthetic',
 now()-interval '3 hours',now()-interval '2 hours',now()-interval '110 minutes',now()-interval '100 minutes',now()-interval '1 hour');
SELECT is(pg_temp.retention256_classify('registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256401/1/00000000-0000-4000-8000-000000256403')->>'reason',NULL,'managed qualification has no blocker');
SELECT is(pg_temp.retention256_classify('tarpaulin-revisions/00000000-0000-4000-8000-000000256404/00000000-0000-4000-8000-000000256405.pdf')->>'reason','revision_writer_finality_unavailable','unproven revision remains blocked independently of qualified original');
SELECT is(pg_temp.retention256_classify('registered/00000000-0000-4000-8000-000000256010/00000000-0000-4000-8000-000000256401/1/00000000-0000-4000-8000-000000256403')->>'deletion_ready',
 'true','qualified managed tuple becomes eligible at actual completed deadline');
SELECT public.coordinate_file_retention(10);
CREATE TEMP TABLE retention256_claim AS SELECT public.claim_file_retention_cleanup() AS claim;
SELECT is(claim->>'object_id','00000000-0000-4000-8000-000000256402','claim binds exact discovered object ID') FROM retention256_claim;
SELECT throws_ok($$UPDATE public.orders SET completed_at=now() WHERE id='00000000-0000-4000-8000-000000256404'$$,'55000','Order lifecycle retired for retention cleanup','claim fences lifecycle changes before provider dispatch');
SELECT is(public.dispatch_file_retention_cleanup((claim->>'claim_id')::uuid),true,'fresh exact-tuple dispatch is accepted') FROM retention256_claim;
SELECT is(public.dispatch_file_retention_cleanup((claim->>'claim_id')::uuid),false,'claim cannot dispatch twice') FROM retention256_claim;
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'active claim excludes concurrent cleanup');
SELECT is(public.record_file_retention_cleanup((claim->>'claim_id')::uuid,'uncertain','{"physical_erasure":false,"absent":false}'),true,
 'ambiguous outcome is durably recorded without reporting absence') FROM retention256_claim;
SELECT is(public.dispatch_file_retention_cleanup((claim->>'claim_id')::uuid),false,'ambiguous request is never redispatched') FROM retention256_claim;
SELECT is(public.record_file_retention_cleanup((claim->>'claim_id')::uuid,'uncertain','{"physical_erasure":false,"absent":false}'),true,
 'identical observation retry is idempotent') FROM retention256_claim;
SELECT is(public.record_file_retention_cleanup((claim->>'claim_id')::uuid,'acknowledged','{"physical_erasure":false,"absent":true}'),false,
 'later unproven absence cannot overwrite uncertainty') FROM retention256_claim;
SELECT is(public.inspect_file_retention_reviews(NULL,NULL,20)->>'authorizes_deletion','false','review view never authorizes deletion');
SELECT ok(jsonb_array_length(public.inspect_file_retention_reviews(NULL,NULL,20)->'objects')>0,'ambiguous object is visible in bounded review');
SELECT ok(jsonb_array_length(public.inspect_file_retention_reviews(NULL,NULL,20)->'expirations')>0,'expired drafts remain visible without discovered objects');
SELECT ok(NOT has_function_privilege('authenticated','public.inspect_file_retention_reviews(uuid,text,integer)','EXECUTE'),'customers cannot read operational review');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.inspect_file_retention_reviews(NULL,NULL,20)->'expirations') e WHERE e->>'submission_id'='00000000-0000-4000-8000-000000256501' AND e->>'review_reason'='writer_and_identity_review'),'Manual expiration remains visible for independent writer review');
SELECT ok((SELECT NOT polpermissive AND polcmd='w' FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'),'Manual no-mutation policy remains restrictive');
SELECT is((SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_file_retention' AND c.relkind='r'),4::bigint,'three retention tables and one separate System audit table');
SELECT ok((SELECT bool_and(c.relrowsecurity AND c.relforcerowsecurity AND c.relowner IN ('swiftpress_function_owner'::regrole,'swiftpress_manual_retention_owner'::regrole))
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_file_retention' AND c.relkind='r'),'all private tables retain restricted ownership and FORCE RLS');
SELECT ok(NOT has_table_privilege('swiftpress_function_owner','storage.objects','DELETE'),'retention owner has no Storage catalog DELETE authority');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_file_retention.objects','UPDATE'),'service cannot bypass claim RPC with a direct manifest update');
SELECT is((SELECT count(*) FROM pg_indexes WHERE schemaname='swiftpress_file_retention' AND indexname IN ('retention_objects_due','retention_expirations_retry')),2::bigint,'bounded work has both private scheduling indexes');
SELECT throws_ok($$SELECT public.inspect_file_retention_reviews(NULL,NULL,21)$$,'22023','Invalid review bound','review cannot request an unbounded result');
SELECT * FROM finish();
ROLLBACK;
