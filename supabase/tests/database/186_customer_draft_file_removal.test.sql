BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'exactly 43 public application tables remain');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls FROM pg_roles WHERE rolname='swiftpress_file_removal_owner'),'removal owner is non-login and non-bypass');
SELECT ok((SELECT bool_and(prosecdef AND proconfig @> ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(proowner)='swiftpress_file_removal_owner') FROM pg_proc WHERE oid IN (
  'public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid)'::regprocedure,
  'public.finalize_registered_customer_draft_file_removal(uuid,uuid,uuid)'::regprocedure,
  'public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)'::regprocedure,
  'public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid)'::regprocedure,
  'public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)'::regprocedure)),
  'all external removal functions use the dedicated definer and safe search path');
SELECT is(has_function_privilege('service_role','public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)','EXECUTE'),true,'service role can prepare Guest removal');
SELECT is(has_function_privilege('service_role','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE'),false,'service role cannot execute internal removal core');
SELECT is(has_function_privilege('service_role','public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid)','EXECUTE'),true,'service role can execute external Guest finalizer');
SELECT is(has_function_privilege('service_role','public.claim_guest_customer_removed_file_cleanup(integer)','EXECUTE'),true,'service role can claim terminal Guest removal cleanup');
SELECT is(has_function_privilege('anon','public.claim_guest_customer_removed_file_cleanup(integer)','EXECUTE'),false,'browser cannot claim terminal Guest removal cleanup');
SELECT is(has_function_privilege('anon','public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)','EXECUTE'),false,'anon cannot prepare Guest removal');
SELECT is(has_function_privilege('authenticated','public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)','EXECUTE'),false,'authenticated cannot prepare Guest removal');
SELECT is(has_function_privilege('anon','public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)','EXECUTE'),false,'anon cannot claim Guest staged cleanup');
SELECT is(has_function_privilege('authenticated','public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)','EXECUTE'),false,'authenticated cannot claim Guest staged cleanup');
SELECT ok(NOT has_table_privilege('anon','public.order_files','DELETE') AND
  NOT has_table_privilege('authenticated','public.order_files','DELETE') AND
  NOT has_table_privilege('service_role','public.order_files','DELETE') AND
  NOT has_table_privilege('anon','public.order_files','INSERT'),
  'browser and service roles have no direct file deletion or tombstone insertion');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.order_files'::regclass) AND
  EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='order_files'
    AND policyname='order_files_file_removal_staged_claim' AND cmd='INSERT'
    AND roles=ARRAY['swiftpress_file_removal_owner']::name[]),
  'tombstone insertion is protected by RLS');
SELECT ok(pg_get_functiondef('public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure)
  LIKE '%swiftpress:file-analysis:file:%',
  'removal uses the exact AFA advisory lock namespace');
SELECT ok(pg_get_functiondef('public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)'::regprocedure)
  LIKE '%swiftpress:order-files:%' AND
  pg_get_functiondef('public.register_guest_staged_file(uuid,text,text,text)'::regprocedure)
  LIKE '%swiftpress:order-files:%',
  'Guest claim and registration share the exact object lock');
SELECT ok(pg_get_functiondef('public.validate_service_file_limit()'::regprocedure)
  LIKE '%NEW.deleted_at IS NOT NULL%' AND
  pg_get_functiondef('public.validate_service_file_limit()'::regprocedure)
  LIKE '%NEW.size_bytes>v_maximum_file_size_bytes%',
  'active file limit enforcement remains after the narrow tombstone exception');

INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000186001','Removal Test Branch','186 Test Avenue',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000186001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000186010','authenticated','authenticated','remove186@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000186011','authenticated','authenticated','other186@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000186010','Removal Test Customer','customer',NULL,true),
('00000000-0000-4000-8000-000000186011','Other Test Customer','customer',NULL,true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES
('00000000-0000-4000-8000-000000186020','00000000-0000-4000-8000-000000186001',
  extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '2 hours');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at) VALUES
('00000000-0000-4000-8000-000000186101','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186102','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','photo_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186103','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','tarpaulin_printing','registered','draft',now());
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186104','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186020','photo_print','walk_in','draft',now()+interval '2 hours'),
('00000000-0000-4000-8000-000000186105','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186020','bw_print','walk_in','draft',now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status) VALUES
('00000000-0000-4000-8000-000000186201','00000000-0000-4000-8000-000000186101',1,'registered','pending.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1','pending'),
('00000000-0000-4000-8000-000000186202','00000000-0000-4000-8000-000000186102',1,'registered','photo.jpg','image/jpeg','jpg',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186102/1','valid'),
('00000000-0000-4000-8000-000000186203','00000000-0000-4000-8000-000000186103',1,'registered','banner.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186103/1','valid'),
('00000000-0000-4000-8000-000000186204','00000000-0000-4000-8000-000000186104',1,'walk_in_temporary','guest.jpg','image/jpeg','jpg',100,'order-files','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186104/1','invalid');
INSERT INTO storage.objects(bucket_id,name,metadata) VALUES
('order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1','{"size":100,"mimetype":"application/pdf"}'),
('order-files','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1','{"size":1000000000,"mimetype":"application/pdf"}');

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at) VALUES
('00000000-0000-4000-8000-000000186111','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186112','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186113','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186114','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count) VALUES
('00000000-0000-4000-8000-000000186211','00000000-0000-4000-8000-000000186111',1,'registered','queued.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186111/1','valid',1),
('00000000-0000-4000-8000-000000186212','00000000-0000-4000-8000-000000186112',1,'registered','processing.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186112/1','valid',1),
('00000000-0000-4000-8000-000000186213','00000000-0000-4000-8000-000000186113',1,'registered','completed.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186113/1','valid',1),
('00000000-0000-4000-8000-000000186214','00000000-0000-4000-8000-000000186114',1,'registered','failed.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186114/1','valid',1);
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,error_code,started_at,completed_at) VALUES
('00000000-0000-4000-8000-000000186311','00000000-0000-4000-8000-000000186211','bw_print','queued',NULL,NULL,NULL,NULL,NULL),
('00000000-0000-4000-8000-000000186312','00000000-0000-4000-8000-000000186212','bw_print','processing',NULL,NULL,NULL,now(),NULL),
('00000000-0000-4000-8000-000000186313','00000000-0000-4000-8000-000000186213','bw_print','completed','test-186',1,NULL,now(),now()),
('00000000-0000-4000-8000-000000186314','00000000-0000-4000-8000-000000186214','bw_print','failed',NULL,NULL,'test',now(),NULL);

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.prepare_registered_customer_draft_file_removal(
  '00000000-0000-4000-8000-000000186010','00000000-0000-4000-8000-000000186101','00000000-0000-4000-8000-000000186201')->>'status'),'prepared','own pending file retires');
SELECT is((public.prepare_registered_customer_draft_file_removal(
  '00000000-0000-4000-8000-000000186011','00000000-0000-4000-8000-000000186101','00000000-0000-4000-8000-000000186201')->>'status'),'protected','wrong customer fails closed');
SELECT is((public.finalize_registered_customer_draft_file_removal(
  '00000000-0000-4000-8000-000000186010','00000000-0000-4000-8000-000000186101','00000000-0000-4000-8000-000000186201')->>'status'),'retryable','finalizer refuses live original Storage object');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186111','00000000-0000-4000-8000-000000186211')->>'status'),'protected','queued AFA protects file');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186112','00000000-0000-4000-8000-000000186212')->>'status'),'protected','processing AFA protects file');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186113','00000000-0000-4000-8000-000000186213')->>'status'),'protected','completed AFA protects file');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186114','00000000-0000-4000-8000-000000186214')->>'status'),'protected','failed AFA protects file');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186102','00000000-0000-4000-8000-000000186202')->>'status'),'prepared','valid Registered Photo file is removable before configuration');
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186103','00000000-0000-4000-8000-000000186203')->>'status'),'prepared','valid Registered Tarpaulin file is removable before configuration');
SELECT is((public.prepare_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186104','00000000-0000-4000-8000-000000186204')->>'status'),'prepared','invalid registered Guest file is removable');
SELECT is((public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186104','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186104/1')->>'status'),'registered','physical registered Guest row wins over staged claim');
SELECT is((public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186104/1')->>'status'),'protected','wrong submission path is rejected');
SELECT throws_ok($$SELECT public.claim_guest_unregistered_staged_upload_cleanup(
  '00000000-0000-4000-8000-000000186020',repeat('b',64),
  '00000000-0000-4000-8000-000000186105',
  'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1')$$,
  '28000',NULL,'wrong Guest token cannot claim cleanup');
SELECT is((public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->>'next_file_sequence'),'1','unoccupied Guest slot initially proposed');
SELECT is((public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1')->>'status'),'claimed','unregistered staged object receives durable tombstone');
SELECT set_config('swiftpress.test.staged_file_id',
  public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
    '00000000-0000-4000-8000-000000186105','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1')->>'file_id',true);
RESET ROLE;

-- Active rows still pass through the original service admission checks.
SELECT set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000186010","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_registered_customer_upload_context(
  '00000000-0000-4000-8000-000000186101')->>'can_upload_more'),'false',
  'pending Registered removal quarantines uploads');
SELECT is((public.get_registered_customer_upload_context(
  '00000000-0000-4000-8000-000000186101')->>'next_file_sequence'),NULL,
  'pending Registered removal hides every unused slot');
SELECT is((public.get_registered_customer_upload_context(
  '00000000-0000-4000-8000-000000186101')->>'next_storage_object_name'),NULL,
  'pending Registered removal hides staging path');
RESET ROLE;
SELECT throws_ok($$INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,validation_status)
  VALUES('00000000-0000-4000-8000-000000186111',999,'registered',
  'too-many.pdf','application/pdf','pdf',1,'pending')$$,
  '23514',NULL,'active file sequence remains limited');
SELECT throws_ok($$INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,validation_status)
  VALUES('00000000-0000-4000-8000-000000186111',2,'registered',
  'too-large.pdf','application/pdf','pdf',1000000000000,'pending')$$,
  '23514',NULL,'active file size remains limited');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
  FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186202'),
  'Photo prepare retires only its target file');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
  FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186203'),
  'Tarpaulin prepare retires only its target file');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
  FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186204'),
  'Guest invalid file is retired without collateral registration');
SELECT throws_ok($$INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
  VALUES('00000000-0000-4000-8000-000000186101',2,'registered',
  'later.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/2')$$,
  '55000',NULL,'pending Registered removal blocks an unused active slot');
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot='{"draft_photo_configuration":{}}'::jsonb
  WHERE id='00000000-0000-4000-8000-000000186102'$$,'55000',NULL,'pending removal blocks Photo configuration');
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot='{"draft_tarpaulin_configuration":{}}'::jsonb
  WHERE id='00000000-0000-4000-8000-000000186103'$$,'55000',NULL,'pending removal blocks Tarpaulin configuration');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186102','00000000-0000-4000-8000-000000186202')->>'status'),'removed','Photo file finalizes after configuration was blocked');
SELECT is((public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186103','00000000-0000-4000-8000-000000186203')->>'status'),'removed','Tarpaulin file finalizes after configuration was blocked');
RESET ROLE;
SELECT set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000186010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_registered_customer_upload_context(
  '00000000-0000-4000-8000-000000186102')->>'next_file_sequence'),'1',
  'Registered slot becomes reusable after finalization');
RESET ROLE;
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed' AND
  validation_status='pending' AND size_bytes=1000000000 AND cleanup_claim_id IS NULL
  FROM public.order_files WHERE submission_id='00000000-0000-4000-8000-000000186105'),
  'invalid oversized staged object is durably tombstoned without active admission');
SELECT ok((SELECT branch_locked_at IS NULL FROM public.order_submissions
  WHERE id='00000000-0000-4000-8000-000000186105'),
  'deleted staged tombstone does not establish the first active file branch lock');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->>'next_file_sequence'),NULL,'pending Guest removal quarantines every slot');
SELECT is((public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->>'can_upload_more'),'false','pending Guest removal blocks uploads');
SELECT is((public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->>'next_storage_object_name'),NULL,'pending Guest removal hides staged path');
SELECT is(pg_catalog.jsonb_array_length(public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->'pending_removals'),1,'pending removal is projected without active file');
SELECT is(pg_catalog.jsonb_array_length(public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105')->'files'),0,'tombstone is never an active uploaded file');
SELECT throws_ok($$SELECT public.register_guest_staged_file(
  '00000000-0000-4000-8000-000000186020',repeat('a',64),
  'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1',
  'valid.pdf')$$,'23505','SwiftPress Guest physical file slot is occupied',
  'registration cannot claim a staged cleanup tombstone');
SELECT is((public.finalize_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186105',
  current_setting('swiftpress.test.staged_file_id')::uuid)->>'status'),
  'retryable','Guest tombstone cannot finalize while Storage object exists');
RESET ROLE;

-- A second pre-retired fixture represents the state after the Storage API
-- succeeds; direct SQL mutation of storage.objects is prohibited.
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186106','00000000-0000-4000-8000-000000186001',
  '00000000-0000-4000-8000-000000186020','bw_print','walk_in','draft',now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,
  mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,
  deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186206','00000000-0000-4000-8000-000000186106',1,
  'walk_in_temporary','Canceled staged upload','application/octet-stream','bin',1,
  'order-files','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186106/1',
  'pending',now(),'customer_removed_before_proceed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.finalize_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186106','00000000-0000-4000-8000-000000186206')->>'status'),
  'removed','Guest tombstone finalizes only after Storage absence');
SELECT is((public.get_guest_upload_context('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186106')->>'next_file_sequence'),'1',
  'successful cleanup frees physical slot one');
RESET ROLE;

-- Additional status, dependency, and lifecycle fixtures stay in this rolled-back test.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at) VALUES
('00000000-0000-4000-8000-000000186121','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
('00000000-0000-4000-8000-000000186125','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186010','tarpaulin_printing','registered','draft',now());
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186122','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186020','bw_print','walk_in','draft',now()+interval '2 hours'),
('00000000-0000-4000-8000-000000186123','00000000-0000-4000-8000-000000186001','00000000-0000-4000-8000-000000186020','photo_print','walk_in','draft',now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186221','00000000-0000-4000-8000-000000186121',1,'registered','invalid.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186121/1','invalid',NULL,NULL),
('00000000-0000-4000-8000-000000186222','00000000-0000-4000-8000-000000186122',1,'walk_in_temporary','pending.pdf','application/pdf','pdf',100,'order-files','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186122/1','pending',NULL,NULL),
('00000000-0000-4000-8000-000000186223','00000000-0000-4000-8000-000000186123',1,'walk_in_temporary','photo.jpg','image/jpeg','jpg',100,'order-files','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186123/1','valid',NULL,NULL),
('00000000-0000-4000-8000-000000186225','00000000-0000-4000-8000-000000186125',1,'registered','banner.jpg','image/jpeg','jpg',100,'order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186125/1','valid',now(),'customer_removed_before_proceed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186121','00000000-0000-4000-8000-000000186221')->>'status'),'prepared','invalid Registered file remains eligible');
SELECT is((public.prepare_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186122','00000000-0000-4000-8000-000000186222')->>'status'),'prepared','pending Guest file remains eligible');
SELECT is((public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186123','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186123/1')->>'status'),'registered','active Guest registration wins over staged cleanup');
SELECT is((public.prepare_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186123','00000000-0000-4000-8000-000000186223')->>'status'),'prepared','valid Guest Photo file is eligible before configuration');
SELECT is((public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186125','00000000-0000-4000-8000-000000186225')->>'status'),'removed','pre-retired Tarpaulin row without Storage finalizes');
SELECT is((public.claim_guest_unregistered_staged_upload_cleanup('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186122','walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186122/1')->>'status'),'registered','retired registered file is not mistaken for a staged tombstone');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186225'),
  'Tarpaulin physical slot is released only by finalization');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id IN (
  '00000000-0000-4000-8000-000000186311','00000000-0000-4000-8000-000000186312',
  '00000000-0000-4000-8000-000000186313','00000000-0000-4000-8000-000000186314')),4::bigint,
  'removal does not mutate protected AFA rows');
SELECT ok((SELECT branch_locked_at IS NOT NULL FROM public.order_submissions
  WHERE id='00000000-0000-4000-8000-000000186123'),
  'Guest first-active-file branch lock survives file retirement');
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot='{"draft_photo_configuration":{}}'::jsonb
  WHERE id='00000000-0000-4000-8000-000000186123'$$,'55000',NULL,'pending Guest removal blocks Photo configuration');
INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES
('00000000-0000-4000-8000-000000186121','staple',1);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.finalize_guest_draft_file_removal('00000000-0000-4000-8000-000000186020',repeat('a',64),
  '00000000-0000-4000-8000-000000186123','00000000-0000-4000-8000-000000186223')->>'status'),'removed','Guest Photo file finalizes after configuration was blocked');
SELECT is((public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186121','00000000-0000-4000-8000-000000186221')->>'status'),'protected','finishing dependency blocks finalization');
RESET ROLE;

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000186126','00000000-0000-4000-8000-000000186001',
  '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,
  mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,
  deleted_at,deletion_reason)
VALUES('00000000-0000-4000-8000-000000186226','00000000-0000-4000-8000-000000186126',1,
  'registered','retained.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186126/1',
  'valid',now(),'retention_cleanup');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT isnt((public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000186010',
  '00000000-0000-4000-8000-000000186126','00000000-0000-4000-8000-000000186226')->>'status'),
  'removed','finalizer cannot remove a row with another deletion reason');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186226'),
  'wrong-reason row remains physically intact');
SELECT ok((SELECT confdeltype='r' FROM pg_constraint
  WHERE conname='submission_finishing_items_target_file_fkey'),
  'file-linked finishing FK remains ON DELETE RESTRICT');
SELECT ok(pg_get_functiondef('public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure)
  LIKE '%f.order_id IS NOT NULL%',
  'order-linked row is explicitly refused before finalization');

-- Terminal cleanup has a distinct trusted claim. It must not steal a
-- customer-retryable Guest tombstone from an open session.
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(25)),
  0::bigint,'active Guest pending removal remains customer retryable');
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,
  submission_expires_at,terminated_at,termination_reason,sanitized_at)
VALUES('00000000-0000-4000-8000-000000186021',
  '00000000-0000-4000-8000-000000186001','sanitized:test-186',
  'terminated',now()+interval '2 hours',now(),'submission_timeout',now());
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,
  order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186131','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','bw_print','walk_in','draft',now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,validation_status,deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186231','00000000-0000-4000-8000-000000186131',1,
 'walk_in_temporary','pending.pdf','application/pdf','pdf',100,'order-files',
 'walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186131/1',
 'pending',now(),'customer_removed_before_proceed');
INSERT INTO storage.objects(bucket_id,name,metadata) VALUES
('order-files','walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186131/1',
 '{"size":100,"mimetype":"application/pdf"}');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT set_config('swiftpress.test.terminal_claim',
  (SELECT cleanup_claim_id::text FROM public.claim_guest_customer_removed_file_cleanup(1)
    WHERE file_id='00000000-0000-4000-8000-000000186231'),true);
RESET ROLE;
SELECT ok(current_setting('swiftpress.test.terminal_claim')<>'' AND
  (SELECT cleanup_claimed_at IS NOT NULL AND cleanup_claim_id::text=current_setting('swiftpress.test.terminal_claim')
   FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186231'),
  'terminal claim durably records matching claim timestamp and ID');
SET LOCAL ROLE service_role;
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(1)
  WHERE file_id='00000000-0000-4000-8000-000000186231'),0::bigint,
  'second worker cannot claim a live terminal removal');
SELECT is(public.release_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186231','00000000-0000-4000-8000-000000186999'),false,
  'wrong claim ID cannot release terminal removal');
SELECT is(public.finalize_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186231','00000000-0000-4000-8000-000000186999'),false,
  'wrong claim ID cannot finalize terminal removal');
SELECT is(public.finalize_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186231',current_setting('swiftpress.test.terminal_claim')::uuid),false,
  'terminal finalizer refuses live Storage object');
SELECT is(public.release_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186231',current_setting('swiftpress.test.terminal_claim')::uuid),true,
  'Storage failure can release terminal claim for retry');
RESET ROLE;
SELECT ok((SELECT cleanup_claim_id IS NULL AND deleted_at IS NOT NULL FROM public.order_files
  WHERE id='00000000-0000-4000-8000-000000186231'),
  'released terminal tombstone remains retryable');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,
  order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186132','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','bw_print','walk_in','draft',now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,validation_status,deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186232','00000000-0000-4000-8000-000000186132',1,
 'walk_in_temporary','pending.pdf','application/pdf','pdf',100,'order-files',
 'walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186132/1',
 'pending',now(),'customer_removed_before_proceed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT set_config('swiftpress.test.final_claim',
  (SELECT cleanup_claim_id::text FROM public.claim_guest_customer_removed_file_cleanup(2)
    WHERE file_id='00000000-0000-4000-8000-000000186232'),true);
SELECT is(public.finalize_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186232',current_setting('swiftpress.test.final_claim')::uuid),true,
  'Storage-absent terminal tombstone finalizes with matching claim');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186232')
  AND EXISTS(SELECT 1 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186231'),
  'terminal finalizer physically deletes only its claimed tombstone');
SELECT set_config('swiftpress.test.stale_claim',
  (SELECT cleanup_claim_id::text FROM public.order_files
    WHERE id='00000000-0000-4000-8000-000000186231'),true);
UPDATE public.order_files SET cleanup_claimed_at=now()-interval '16 minutes'
  WHERE id='00000000-0000-4000-8000-000000186231';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT set_config('swiftpress.test.reclaimed_id',
  (SELECT cleanup_claim_id::text FROM public.claim_guest_customer_removed_file_cleanup(1)
    WHERE file_id='00000000-0000-4000-8000-000000186231'),true);
SELECT ok(current_setting('swiftpress.test.reclaimed_id')<>'' AND
  current_setting('swiftpress.test.reclaimed_id')<>current_setting('swiftpress.test.stale_claim'),
  'stale terminal claim becomes reclaimable after fifteen minutes');
SELECT is(public.finalize_guest_customer_removed_file_cleanup(
  '00000000-0000-4000-8000-000000186231',current_setting('swiftpress.test.stale_claim')::uuid),false,
  'reclaimed terminal row rejects the previous worker claim ID');
RESET ROLE;
SELECT throws_ok($$UPDATE public.order_files SET cleanup_claimed_at=now(),
  cleanup_claim_id='00000000-0000-4000-8000-000000186998'
  WHERE id='00000000-0000-4000-8000-000000186226'$$,'23514',NULL,
  'unrelated deleted reason cannot acquire cleanup claim');

-- Even a terminal credential cannot turn downstream configuration or a
-- canonical order into disposable staged metadata.
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,
  order_type,status,expires_at,calculation_snapshot) VALUES
('00000000-0000-4000-8000-000000186135','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','photo_print','walk_in','draft',
 now()+interval '2 hours','{"draft_photo_configuration":{}}');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,validation_status,deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186235','00000000-0000-4000-8000-000000186135',1,
 'walk_in_temporary','photo.jpg','image/jpeg','jpg',100,'order-files',
 'walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186135/1',
 'pending',now(),'customer_removed_before_proceed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(10)
  WHERE file_id='00000000-0000-4000-8000-000000186235'),0::bigint,
  'terminal Photo configuration protects tombstone from background cleanup');
RESET ROLE;
SELECT throws_ok($$INSERT INTO public.order_submissions(id,branch_id,guest_session_id,
  service_code,order_type,status,expires_at,calculation_snapshot) VALUES
  ('00000000-0000-4000-8000-000000186136','00000000-0000-4000-8000-000000186001',
   '00000000-0000-4000-8000-000000186021','tarpaulin_printing','walk_in','draft',
   now()+interval '2 hours','{"draft_tarpaulin_configuration":{}}')$$,
  '23514',NULL,'Guest Tarpaulin configuration is structurally excluded');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,
  order_type,status,expires_at) VALUES
('00000000-0000-4000-8000-000000186134','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','bw_print','walk_in','draft',
 now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,validation_status,page_count) VALUES
('00000000-0000-4000-8000-000000186234','00000000-0000-4000-8000-000000186134',1,
 'walk_in_temporary','analyzed.pdf','application/pdf','pdf',100,'order-files',
 'walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186134/1',
 'valid',1);
INSERT INTO public.file_analyses(id,file_id,service_code,status) VALUES
('00000000-0000-4000-8000-000000186334','00000000-0000-4000-8000-000000186234',
 'bw_print','queued');
UPDATE public.order_files SET deleted_at=now(),
  deletion_reason='customer_removed_before_proceed'
  WHERE id='00000000-0000-4000-8000-000000186234';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(10)
  WHERE file_id='00000000-0000-4000-8000-000000186234'),0::bigint,
  'terminal AFA dependency protects file from background cleanup');
RESET ROLE;
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,
  order_type,status,expires_at,paper_size,quantity,total_pages,subtotal_amount,
  total_amount,calculation_snapshot,configuration_locked_at) VALUES
('00000000-0000-4000-8000-000000186137','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','bw_print','walk_in','converted',
 now()+interval '2 hours','a4',1,1,10,10,'{}',now());
-- Build a synthetic canonical-order fixture without running production
-- admission. Test 191 uses the same transaction-local trigger technique.
ALTER TABLE public.orders DISABLE TRIGGER USER;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,
  guest_session_id,service_code,order_type,status,queue_lane,quantity,
  paper_size,total_pages,total_amount,customer_display_name_snapshot,
  service_display_name_snapshot,pricing_snapshot) VALUES
('00000000-0000-4000-8000-000000186437','REM-186-CANONICAL',
 '00000000-0000-4000-8000-000000186137','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186021','bw_print','walk_in','pending','standard',
 1,'a4',1,10,'Guest 186','B&W Print','{}');
ALTER TABLE public.orders ENABLE TRIGGER USER;
INSERT INTO public.order_files(id,submission_id,order_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,validation_status,deleted_at,deletion_reason) VALUES
('00000000-0000-4000-8000-000000186237','00000000-0000-4000-8000-000000186137',
 '00000000-0000-4000-8000-000000186437',1,'walk_in_temporary',
 'linked.pdf','application/pdf','pdf',100,'order-files',
 'walk-in/00000000-0000-4000-8000-000000186021/00000000-0000-4000-8000-000000186137/1',
 'pending',now(),'customer_removed_before_proceed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(10)
  WHERE file_id='00000000-0000-4000-8000-000000186237'),0::bigint,
  'canonical order and order-linked tombstone are never background-cleanable');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
