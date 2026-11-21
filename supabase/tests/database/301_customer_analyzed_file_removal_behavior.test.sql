-- CR08 reviewed regression: accepted analyzed documents retire logically without
-- crossing customer/Guest boundaries or erasing analysis evidence/Storage bytes.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(15);
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000301001','CR08 disposable branch','Temporary test only',true);
UPDATE public.branches SET operating_hours=
 (SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
 WHERE id='00000000-0000-4000-8000-000000301001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000301010','authenticated','authenticated','cr08-301@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000301011','authenticated','authenticated','cr08-other@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
 ('00000000-0000-4000-8000-000000301010','CR08 fixture owner','customer',true),
 ('00000000-0000-4000-8000-000000301011','CR08 fixture foreign','customer',true);
-- CR-08 Guest fixture uses the same protected staff-onboarding contract as production.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000301901','authenticated','authenticated',
 'cr08-301-admin@example.invalid','','{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-4000-8000-000000301901','CR08 synthetic Branch Admin',
 'branch_admin','00000000-0000-4000-8000-000000301001',true);
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(
 staff_onboarding,'00000000-0000-4000-8000-000000301901',
 '00000000-0000-4000-8000-000000301911')
WHERE id='00000000-0000-4000-8000-000000301001';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000301901','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301911','00000000-0000-4000-8000-000000301921','accepted');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000301901','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301911','00000000-0000-4000-8000-000000301921','setup');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000301901','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301911','00000000-0000-4000-8000-000000301921','signout');
SELECT public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000301901','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301911','00000000-0000-4000-8000-000000301922','login');
RESET ROLE;
DO $verify_cr08_onboarding$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.branches
   WHERE id='00000000-0000-4000-8000-000000301001'
     AND is_active AND staff_onboarding->>'state'='completed'
     AND public.swiftpress_branch_is_open(id,clock_timestamp())) THEN
   RAISE EXCEPTION 'CR08-301 requires legitimately active synthetic branch';
 END IF;
END
$verify_cr08_onboarding$;

INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES
 ('00000000-0000-4000-8000-000000301020','00000000-0000-4000-8000-000000301001',
  extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '2 hours');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,expires_at) VALUES
 ('00000000-0000-4000-8000-000000301101','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301010','bw_print','registered','draft',now(),now()+interval '2 hours');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,branch_locked_at,expires_at) VALUES
 ('00000000-0000-4000-8000-000000301102','00000000-0000-4000-8000-000000301001',
 '00000000-0000-4000-8000-000000301020','colored_print','walk_in','draft',now(),now()+interval '2 hours');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count) VALUES
 ('00000000-0000-4000-8000-000000301201','00000000-0000-4000-8000-000000301101',1,'registered','remove-me.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000301010/00000000-0000-4000-8000-000000301101/1','valid',1),
 ('00000000-0000-4000-8000-000000301202','00000000-0000-4000-8000-000000301101',2,'registered','keep-me.pdf','application/pdf','pdf',100,'order-files','registered/00000000-0000-4000-8000-000000301010/00000000-0000-4000-8000-000000301101/2','valid',1),
 ('00000000-0000-4000-8000-000000301203','00000000-0000-4000-8000-000000301102',1,'walk_in_temporary','guest-remove.pdf','application/pdf','pdf',100,'order-files','walk-in/00000000-0000-4000-8000-000000301020/00000000-0000-4000-8000-000000301102/1','valid',1);
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,started_at,completed_at) VALUES
 ('00000000-0000-4000-8000-000000301301','00000000-0000-4000-8000-000000301201','bw_print','completed','fixture-301',1,now(),now()),
 ('00000000-0000-4000-8000-000000301302','00000000-0000-4000-8000-000000301202','bw_print','completed','fixture-301',1,now(),now()),
 ('00000000-0000-4000-8000-000000301303','00000000-0000-4000-8000-000000301203','colored_print','completed','fixture-301',1,now(),now());
-- Both page and cost IDs are GENERATED ALWAYS AS IDENTITY; let PostgreSQL assign them.
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct) VALUES
 ('00000000-0000-4000-8000-000000301301',1,'bw_text','B&W Text',false,10,0),
 ('00000000-0000-4000-8000-000000301302',1,'bw_text','B&W Text',false,10,0);
INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount)
 VALUES ('00000000-0000-4000-8000-000000301101','document_page','bw_print','Stale document quote',2,10);
INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
 VALUES ('00000000-0000-4000-8000-000000301101','staple',1);
UPDATE public.order_submissions SET total_pages=2,subtotal_amount=20,total_amount=20,
 calculation_snapshot='{"stale_quote":true}'::jsonb
 WHERE id='00000000-0000-4000-8000-000000301101';

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_analyzed_file_removal(
 '00000000-0000-4000-8000-000000301011','00000000-0000-4000-8000-000000301101',
 '00000000-0000-4000-8000-000000301201')->>'status','protected','Foreign customer cannot retire an analyzed document');
SELECT throws_ok($$SELECT public.prepare_guest_analyzed_file_removal(
 '00000000-0000-4000-8000-000000301020',repeat('b',64),
 '00000000-0000-4000-8000-000000301102','00000000-0000-4000-8000-000000301203')$$,
 '28000',NULL,'Wrong Guest token is rejected');
SELECT is(public.prepare_registered_customer_analyzed_file_removal(
 '00000000-0000-4000-8000-000000301010','00000000-0000-4000-8000-000000301101',
 '00000000-0000-4000-8000-000000301201')->>'status','logical_removed',
 'Completed analysis file A can be removed');
RESET ROLE;

SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_after_analysis'
 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000301201'),'File A is retired');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE file_id='00000000-0000-4000-8000-000000301201'),
 1::bigint,'Analysis A remains protected as historical evidence');
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id='00000000-0000-4000-8000-000000301101' AND deleted_at IS NULL),
 1::bigint,'Only file B remains active');
SELECT is((SELECT a.status::text FROM public.file_analyses a WHERE a.file_id='00000000-0000-4000-8000-000000301202'),
 'completed','File B analysis stays completed');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000301101'),
 0::bigint,'All old cost lines are invalidated');
SELECT is((SELECT count(*) FROM public.submission_finishing_items WHERE submission_id='00000000-0000-4000-8000-000000301101'),
 0::bigint,'Old finishing selections are invalidated');
SELECT ok((SELECT total_pages IS NULL AND total_amount=0 AND subtotal_amount=0 AND finishing_amount=0
 AND addon_amount=0 AND calculation_snapshot='{}'::jsonb
 FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000301101'),
 'The stale quotation cannot remain payable');
SELECT ok((SELECT count(*)=1 FROM public.order_files WHERE id='00000000-0000-4000-8000-000000301201' AND original_object_path IS NOT NULL),
 'Original file identity is retained for physical cleanup');

SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_analyzed_file_removal(
 '00000000-0000-4000-8000-000000301010','00000000-0000-4000-8000-000000301101',
 '00000000-0000-4000-8000-000000301201')->>'status','logical_removed',
 'Repeated exact removal is idempotent');
SELECT is(public.prepare_guest_analyzed_file_removal(
 '00000000-0000-4000-8000-000000301020',repeat('a',64),
 '00000000-0000-4000-8000-000000301102','00000000-0000-4000-8000-000000301203')->>'status',
 'logical_removed','Authorized Guest can retire a completed analyzed file');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id='00000000-0000-4000-8000-000000301102' AND deleted_at IS NULL),
 0::bigint,'Retired Guest file does not remain active');
SELECT ok((SELECT total_amount=0 FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000301102'),
 'Guest has no stale payable amount');
SELECT * FROM finish();
ROLLBACK;
