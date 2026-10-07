BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(35);

SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20261001121000'),1::bigint,'Lamination migration applied once');
SELECT ok(EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_lamination_validation_owner' AND NOT rolcanlogin AND NOT rolbypassrls AND NOT rolinherit AND NOT rolsuper),'isolated Lamination owner has safe role attributes');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.roleid JOIN pg_roles member_role ON member_role.oid=m.member WHERE r.rolname='swiftpress_lamination_validation_owner' AND member_role.rolname IN ('anon','authenticated','service_role','swiftpress_registered_order_owner','swiftpress_customer_configuration_owner')),'Lamination owner has no browser, gateway or application-owner membership');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_lamination_validation_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.enforce_bw_lamination_printable_target()'::regprocedure),'trigger is owned by isolated SECURITY DEFINER role');
SELECT ok(NOT has_function_privilege('anon','public.enforce_bw_lamination_printable_target()','EXECUTE') AND NOT has_function_privilege('authenticated','public.enforce_bw_lamination_printable_target()','EXECUTE') AND NOT has_function_privilege('service_role','public.enforce_bw_lamination_printable_target()','EXECUTE'),'trigger has no browser or service-role direct EXECUTE');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enforce_bw_lamination_printable_target' AND NOT tgisinternal),'original Lamination trigger remains active');
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_class WHERE oid IN ('public.order_submissions'::regclass,'public.order_files'::regclass,'public.file_analyses'::regclass,'public.file_page_analyses'::regclass)),'all evidence tables retain RLS');
SELECT ok(NOT EXISTS(SELECT 1 FROM (VALUES('public.order_submissions'),('public.order_files'),('public.file_analyses'),('public.file_page_analyses')) t(name) WHERE has_table_privilege('swiftpress_lamination_validation_owner',t.name,'SELECT')),'isolated owner has no table-wide SELECT grant');
SELECT ok(has_column_privilege('swiftpress_lamination_validation_owner','public.order_submissions','service_code','SELECT') AND has_column_privilege('swiftpress_lamination_validation_owner','public.order_files','submission_id','SELECT') AND has_column_privilege('swiftpress_lamination_validation_owner','public.file_analyses','status','SELECT') AND has_column_privilege('swiftpress_lamination_validation_owner','public.file_page_analyses','analysis_payload','SELECT'),'only required evidence columns are readable');
SELECT ok(NOT has_column_privilege('swiftpress_lamination_validation_owner','public.order_files','original_object_path','SELECT') AND NOT has_column_privilege('swiftpress_lamination_validation_owner','public.file_analyses','summary','SELECT'),'Storage paths and analyzer summaries are unavailable to owner');
SELECT is((SELECT count(*) FROM pg_policies WHERE schemaname='public' AND policyname LIKE '%lamination_validation_select'),4::bigint,'four simple owner-only SELECT policies exist');

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000193001','Lamination Branch 193','QA 193',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000193001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000193011','authenticated','authenticated','lamination-193@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-4000-8000-000000193011','Lamination Customer 193','customer',NULL,true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000193101','00000000-0000-4000-8000-000000193001','00000000-0000-4000-8000-000000193011','bw_print','registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000193201','00000000-0000-4000-8000-000000193101',1,'registered','mixed-193.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/193/mixed.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000193301','00000000-0000-4000-8000-000000193201','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000193301',v.page_number,t.id,t.tier_code,t.display_name,false,v.coverage,0,v.payload
FROM (VALUES(1,'bw_minimum',5::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10}'::jsonb),(2,'bw_blank',0::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0}'::jsonb)) v(page_number,tier_code,coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=v.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000193011","role":"authenticated"}',true);
SET LOCAL statement_timeout='3s';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-4000-8000-000000193101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-4000-8000-000000193201","page_number":2,"quantity":2}]'::jsonb)$$,'22023','SwiftPress B&W Lamination targets must be printable pages','actual blank target rejects promptly');
SELECT lives_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-4000-8000-000000193101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-4000-8000-000000193201","page_number":1,"quantity":2}]'::jsonb)$$,'registered printable target succeeds promptly');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id='00000000-0000-4000-8000-000000193101' AND finishing_code='lamination'),2,'registered Lamination quantity persists');
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000193101','lamination',1,'00000000-0000-4000-8000-000000193201',3)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing page evidence fails closed promptly');
UPDATE public.file_page_analyses SET analysis_payload=analysis_payload-'is_blank' WHERE file_analysis_id='00000000-0000-4000-8000-000000193301' AND page_number=1;
SELECT throws_ok($$UPDATE public.submission_finishing_items SET target_page_number=1 WHERE submission_id='00000000-0000-4000-8000-000000193101' AND finishing_code='lamination'$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing boolean evidence fails closed promptly');
SELECT ok(NOT has_table_privilege('authenticated','public.file_page_analyses','SELECT') AND NOT has_table_privilege('service_role','public.file_page_analyses','SELECT'),'validation adds no browser or gateway analysis-table read');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.roleid WHERE r.rolname='swiftpress_lamination_validation_owner' AND m.member<>'postgres'::regrole),'no application or temporary Lamination role membership remains');

-- Guest configuration exercises the real service-role RPC path. The page
-- fixtures represent trusted persisted V8/V5 analysis, as in Tests 160/169.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $guest_context$
DECLARE v_session uuid; v_token text; v_bw uuid; v_colored uuid;
BEGIN
  SELECT session_id,access_token INTO v_session,v_token
  FROM public.create_guest_session('00000000-0000-4000-8000-000000193001');
  v_bw:=public.create_guest_submission(v_session,v_token,'bw_print');
  v_colored:=public.create_guest_submission(v_session,v_token,'colored_print');
  PERFORM set_config('swiftpress.test193_guest_session',v_session::text,true);
  PERFORM set_config('swiftpress.test193_guest_token',v_token,true);
  PERFORM set_config('swiftpress.test193_guest_bw',v_bw::text,true);
  PERFORM set_config('swiftpress.test193_guest_colored',v_colored::text,true);
END;
$guest_context$;
RESET ROLE;

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES
('00000000-0000-4000-8000-000000193202',current_setting('swiftpress.test193_guest_bw')::uuid,1,'walk_in_temporary','guest-bw-193.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','walk-in/193/bw',2,'valid'),
('00000000-0000-4000-8000-000000193203',current_setting('swiftpress.test193_guest_colored')::uuid,1,'walk_in_temporary','guest-colored-193.pdf','application/pdf','pdf',1024,repeat('c',64),repeat('c',64),'order-files','walk-in/193/colored',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES
('00000000-0000-4000-8000-000000193302','00000000-0000-4000-8000-000000193202','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now()),
('00000000-0000-4000-8000-000000193303','00000000-0000-4000-8000-000000193203','colored_print','completed','colored-printable-color-v5',2,'{"algorithm_version":"colored-printable-color-v5"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000193302',v.page_number,t.id,t.tier_code,t.display_name,false,v.coverage,0,v.payload
FROM (VALUES(1,'bw_minimum',5::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10}'::jsonb),(2,'bw_blank',0::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0}'::jsonb)) v(page_number,tier_code,coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=v.tier_code;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000193303',v.page_number,t.id,t.tier_code,t.display_name,false,v.black_coverage,v.colored_coverage,v.pricing_coverage,v.payload
FROM (VALUES
  (1,'colored_minimum',2::numeric,2::numeric,10::numeric,'{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","is_blank":false,"commercial_coverage_pct":10,"colored_pricing_coverage_pct":10,"color_detection_state":"DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'colored_blank',0::numeric,0::numeric,0::numeric,'{"algorithm_version":"colored-printable-color-v5","page_classification":"BLANK","pricing_family":"blank","is_blank":true,"commercial_coverage_pct":0,"colored_pricing_coverage_pct":0,"color_detection_state":"NOT_DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) v(page_number,tier_code,black_coverage,colored_coverage,pricing_coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='colored_print' AND t.tier_code=v.tier_code;

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193202","page_number":2,"quantity":1}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_bw')),'22023','SwiftPress B&W Lamination targets must be printable pages','Guest actual blank target rejects promptly');
SELECT lives_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193202","page_number":1,"quantity":1}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_bw')),'Guest printable B&W target succeeds promptly');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test193_guest_bw')::uuid AND finishing_code='lamination'),1,'Guest valid B&W Lamination quantity persists');

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193202","page_number":1,"quantity":0}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','zero Lamination quantity is rejected');
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193202","page_number":1,"quantity":-1}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','negative Lamination quantity is rejected');
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193202","page_number":1,"quantity":3}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','Lamination quantity above Copies is rejected');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test193_guest_bw')::uuid AND finishing_code='lamination'),1,'rejected quantities leave the valid target unchanged');

UPDATE public.file_analyses SET status='queued' WHERE id='00000000-0000-4000-8000-000000193302';
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000193101','lamination',1,'00000000-0000-4000-8000-000000193202',1)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','cross-submission target with stale analysis fails closed');
UPDATE public.file_analyses SET status='completed' WHERE id='00000000-0000-4000-8000-000000193302';
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000193101','lamination',1,'00000000-0000-4000-8000-000000193202',1)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','cross-submission target fails closed even with completed evidence');
UPDATE public.file_analyses SET status='queued' WHERE id='00000000-0000-4000-8000-000000193301';
SELECT throws_ok($$UPDATE public.submission_finishing_items SET target_page_number=1 WHERE submission_id='00000000-0000-4000-8000-000000193101' AND finishing_code='lamination'$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing completed B&W analysis fails closed');
UPDATE public.file_analyses SET status='completed' WHERE id='00000000-0000-4000-8000-000000193301';

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193203","page_number":2,"quantity":1}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_colored')),'22023','SwiftPress Colored Lamination targets must be printable pages','Guest Colored blank target is rejected');
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000193203","page_number":1,"quantity":2}]''::jsonb)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_colored')),'Guest Colored printable target persists through canonical configuration');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test193_guest_colored')::uuid AND finishing_code='lamination'),2,'Guest Colored Lamination quantity persists');
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test193_guest_session'),current_setting('swiftpress.test193_guest_token'),current_setting('swiftpress.test193_guest_colored')),'Guest Colored canonical cost calculation succeeds');
RESET ROLE;
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test193_guest_colored')::uuid),60::numeric,'authoritative Lamination cost is PHP 30 times two targeted units');
SELECT ok((SELECT total_amount=coalesce(subtotal_amount,0)+coalesce(finishing_amount,0)+coalesce(addon_amount,0) FROM public.order_submissions WHERE id=current_setting('swiftpress.test193_guest_colored')::uuid),'Guest Colored total remains authoritative sum');
SELECT ok(NOT has_table_privilege('service_role','public.file_analyses','SELECT') AND NOT has_table_privilege('authenticated','public.file_analyses','SELECT'),'Guest configuration does not add direct analysis-table reads');

SELECT * FROM finish();
ROLLBACK;
