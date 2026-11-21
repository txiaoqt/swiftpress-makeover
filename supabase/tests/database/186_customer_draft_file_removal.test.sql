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


-- Updated CR-08 regression against the post-retention / Photo-generation
-- contract. Legacy hard-delete dispatch is retired; the original 186 suite is
-- preserved in Git history. No security trigger is disabled.
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000186001','CR08 regression branch','Disposable fixture',true);
UPDATE public.branches SET operating_hours=(
 SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
 FROM generate_series(1,7) day)
 WHERE id='00000000-0000-4000-8000-000000186001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000186010','authenticated','authenticated',
  'cr08-186-owner@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000186011','authenticated','authenticated',
  'cr08-186-foreign@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000186901','authenticated','authenticated',
  'cr08-186-admin@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000186010','CR08 removal owner','customer',NULL,true),
 ('00000000-0000-4000-8000-000000186011','CR08 foreign customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000186901','CR08 enrolled branch administrator',
  'branch_admin','00000000-0000-4000-8000-000000186001',true);
-- The normal, protected initial onboarding lifecycle; do not disable triggers.
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(
 staff_onboarding,'00000000-0000-4000-8000-000000186901',
 '00000000-0000-4000-8000-000000186911')
 WHERE id='00000000-0000-4000-8000-000000186001';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000186901','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186911','00000000-0000-4000-8000-000000186921','accepted');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000186901','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186911','00000000-0000-4000-8000-000000186921','setup');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000186901','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186911','00000000-0000-4000-8000-000000186921','signout');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000186901','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186911','00000000-0000-4000-8000-000000186922','login');
RESET ROLE;
SELECT ok((SELECT is_active AND staff_onboarding->>'state'='completed' FROM public.branches
 WHERE id='00000000-0000-4000-8000-000000186001'),
 'fixture activation requires genuine protected onboarding');
SELECT ok(public.swiftpress_branch_is_open('00000000-0000-4000-8000-000000186001',clock_timestamp()),
 'fixture branch is open independent of local business hours');
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES
 ('00000000-0000-4000-8000-000000186020','00000000-0000-4000-8000-000000186001',
 extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '2 hours');
INSERT INTO public.order_submissions(
 id,branch_id,customer_id,service_code,order_type,status,branch_locked_at) VALUES
 ('00000000-0000-4000-8000-000000186101','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186102','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','photo_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186103','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','tarpaulin_printing','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186111','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186112','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186113','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now()),
 ('00000000-0000-4000-8000-000000186114','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186010','bw_print','registered','draft',now());
INSERT INTO public.order_submissions(
 id,branch_id,guest_session_id,service_code,order_type,status,branch_locked_at) VALUES
 ('00000000-0000-4000-8000-000000186104','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186020','bw_print','walk_in','draft',now()),
 ('00000000-0000-4000-8000-000000186105','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186020','photo_print','walk_in','draft',now()),
 ('00000000-0000-4000-8000-000000186106','00000000-0000-4000-8000-000000186001',
 '00000000-0000-4000-8000-000000186020','bw_print','walk_in','draft',now());
-- Old 4-segment Photo fixtures require an admitted legacy writer generation.
-- This is the actual Photo guard contract; no trigger or policy is bypassed.
INSERT INTO swiftpress_abandoned_drafts.writes(
 submission_id,logical_file_sequence,bucket,object_path,writer) VALUES
 ('00000000-0000-4000-8000-000000186102',1,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186102/1',
  'registered_direct'),
 ('00000000-0000-4000-8000-000000186105',1,'order-files',
  'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1',
  'guest_signed');
INSERT INTO public.order_files(
 id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,
 size_bytes,original_bucket,original_object_path,validation_status,page_count) VALUES
 ('00000000-0000-4000-8000-000000186201','00000000-0000-4000-8000-000000186101',1,
  'registered','pending.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1','pending',NULL),
 ('00000000-0000-4000-8000-000000186202','00000000-0000-4000-8000-000000186102',1,
  'registered','photo.jpg','image/jpeg','jpg',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186102/1','valid',NULL),
 ('00000000-0000-4000-8000-000000186203','00000000-0000-4000-8000-000000186103',1,
  'registered','banner.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186103/1','valid',NULL),
 ('00000000-0000-4000-8000-000000186204','00000000-0000-4000-8000-000000186104',1,
  'walk_in_temporary','invalid.pdf','application/pdf','pdf',100,'order-files',
  'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186104/1','invalid',NULL),
 ('00000000-0000-4000-8000-000000186205','00000000-0000-4000-8000-000000186105',1,
  'walk_in_temporary','guest-photo.jpg','image/jpeg','jpg',100,'order-files',
  'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186105/1','valid',NULL),
 ('00000000-0000-4000-8000-000000186211','00000000-0000-4000-8000-000000186111',1,
  'registered','queued.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186111/1','valid',1),
 ('00000000-0000-4000-8000-000000186212','00000000-0000-4000-8000-000000186112',1,
  'registered','processing.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186112/1','valid',1),
 ('00000000-0000-4000-8000-000000186213','00000000-0000-4000-8000-000000186113',1,
  'registered','completed.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186113/1','valid',1),
 ('00000000-0000-4000-8000-000000186214','00000000-0000-4000-8000-000000186114',1,
  'registered','failed.pdf','application/pdf','pdf',100,'order-files',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186114/1','valid',1);
INSERT INTO public.file_analyses(
 id,file_id,service_code,status,engine_version,total_pages,error_code,started_at,completed_at) VALUES
 ('00000000-0000-4000-8000-000000186311','00000000-0000-4000-8000-000000186211','bw_print','queued',NULL,NULL,NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000186312','00000000-0000-4000-8000-000000186212','bw_print','processing',NULL,NULL,NULL,now(),NULL),
 ('00000000-0000-4000-8000-000000186313','00000000-0000-4000-8000-000000186213','bw_print','completed','test-186',1,NULL,now(),now()),
 ('00000000-0000-4000-8000-000000186314','00000000-0000-4000-8000-000000186214','bw_print','failed',NULL,NULL,'test',now(),NULL);
INSERT INTO storage.objects(bucket_id,name,metadata) VALUES
 ('order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1',
  '{"size":100,"mimetype":"application/pdf"}'),
 ('order-files','registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186102/1',
  '{"size":100,"mimetype":"image/jpeg"}');
-- Legacy wrapper: unauthenticated or cross-actor direct execution is never allowed.
SELECT ok((SELECT count(*)=4 FROM public.file_analyses WHERE id IN
 ('00000000-0000-4000-8000-000000186311',
  '00000000-0000-4000-8000-000000186312',
  '00000000-0000-4000-8000-000000186313',
  '00000000-0000-4000-8000-000000186314')), 'Four AFA states are present');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186011',
 '00000000-0000-4000-8000-000000186101',
 '00000000-0000-4000-8000-000000186201')->>'status',
 'protected','Foreign customer cannot retire another customer file');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186111',
 '00000000-0000-4000-8000-000000186211')->>'status','protected','Queued AFA remains protected');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186112',
 '00000000-0000-4000-8000-000000186212')->>'status','protected','Processing AFA remains protected');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186113',
 '00000000-0000-4000-8000-000000186213')->>'status','protected','Completed AFA remains protected by pre-analysis RPC');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186114',
 '00000000-0000-4000-8000-000000186214')->>'status','protected','Failed AFA remains protected');
SELECT throws_ok($$SELECT public.prepare_guest_draft_file_removal(
 '00000000-0000-4000-8000-000000186020',repeat('b',64),
 '00000000-0000-4000-8000-000000186104','00000000-0000-4000-8000-000000186204')$$,
 '28000',NULL::text,'Incorrect Guest access token is rejected');
SELECT is(public.prepare_guest_draft_file_removal(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186106',
 '00000000-0000-4000-8000-000000186204')->>'status',
 'already_removed','Unknown file in own draft is not treated as authorized removal');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186101',
 '00000000-0000-4000-8000-000000186201')->>'status',
 'logical_removed','Pending Registered document retires logically');
SELECT is(public.finalize_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186101',
 '00000000-0000-4000-8000-000000186201')->>'status',
 'retryable','Legacy finalizer cannot falsely attest physical deletion');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186102',
 '00000000-0000-4000-8000-000000186202')->>'status',
 'logical_removed','Valid Registered Photo retires without physical erasure');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186103',
 '00000000-0000-4000-8000-000000186203')->>'status',
 'logical_removed','Valid Tarpaulin retires without physical erasure');
SELECT is(public.prepare_guest_draft_file_removal(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186104',
 '00000000-0000-4000-8000-000000186204')->>'status',
 'logical_removed','Invalid Guest document retires logically');
SELECT is(public.prepare_guest_draft_file_removal(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186105',
 '00000000-0000-4000-8000-000000186205')->>'status',
 'logical_removed','Valid Guest Photo retires logically');
SELECT is(public.prepare_registered_customer_draft_file_removal(
 '00000000-0000-4000-8000-000000186010',
 '00000000-0000-4000-8000-000000186102',
 '00000000-0000-4000-8000-000000186202')->>'status',
 'logical_removed','Repeated Photo removal preserves the logical receipt');
SELECT is(public.finalize_guest_draft_file_removal(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186105',
 '00000000-0000-4000-8000-000000186205')->>'status',
 'retryable','Guest Photo finalizer cannot issue unproved physical completion');
SELECT is(public.claim_guest_unregistered_staged_upload_cleanup(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186106',
 'walk-in/00000000-0000-4000-8000-000000186020/00000000-0000-4000-8000-000000186106/1')->>'status',
 'retryable','Unregistered legacy path cannot manufacture a physical cleanup claim');
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(25)),
 0::bigint,'Retired legacy terminal claimant cannot dispatch deletes');
RESET ROLE;

SELECT ok((SELECT deleted_at IS NOT NULL
 AND deletion_reason='customer_removed_before_proceed' AND original_object_path=
 'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1'
 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186201'),
 'Registered original Storage identity survives logical removal');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
 AND retention_delete_at IS NULL FROM public.order_files
 WHERE id='00000000-0000-4000-8000-000000186202'),
 'Photo tombstone preserves removal reason and has no direct retention deadline');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186203'),
 'Tarpaulin tombstone is retained for trusted future cleanup');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186204'),
 'Guest document tombstone is retained');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed'
 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000186205'),
 'Guest Photo tombstone is retained');
SELECT is((SELECT count(*) FROM public.order_files WHERE id IN
 ('00000000-0000-4000-8000-000000186201',
  '00000000-0000-4000-8000-000000186202',
  '00000000-0000-4000-8000-000000186203',
  '00000000-0000-4000-8000-000000186204',
  '00000000-0000-4000-8000-000000186205')),
 5::bigint,'Removal never hard-deletes historical file rows');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id IN
 ('00000000-0000-4000-8000-000000186311',
  '00000000-0000-4000-8000-000000186312',
  '00000000-0000-4000-8000-000000186313',
  '00000000-0000-4000-8000-000000186314')),
 4::bigint,'All AFA processing history survives other file removals');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='order-files' AND name IN
 ('registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186101/1',
  'registered/00000000-0000-4000-8000-000000186010/00000000-0000-4000-8000-000000186102/1')),
 2::bigint,'Logical removal never erases existing Storage records');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000186010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_registered_customer_upload_context(
 '00000000-0000-4000-8000-000000186101')->>'can_upload_more',
 'false','Non-Photo pending tombstone quarantines uploads');
SELECT is(public.get_registered_customer_upload_context(
 '00000000-0000-4000-8000-000000186101')->>'next_file_sequence',
 NULL,'Non-Photo pending tombstone hides slot proposals');
SELECT is(public.get_registered_customer_upload_context(
 '00000000-0000-4000-8000-000000186102')->>'next_file_sequence',
 '2','Photo replacement uses generation 2 rather than reusing generation 1');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.get_guest_upload_context(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186104')->>'can_upload_more',
 'false','Guest non-Photo pending removal quarantines upload');
SELECT is(public.get_guest_upload_context(
 '00000000-0000-4000-8000-000000186020',repeat('a',64),
 '00000000-0000-4000-8000-000000186105')->>'next_file_sequence',
 '2','Guest Photo replacement advances monotonically');
RESET ROLE;

-- This transaction leaves no synthetic rows, Auth users, Storage pointers,
-- writer attempts, onboarding state, or policy changes in the QA database.
SELECT * FROM finish();
ROLLBACK;
