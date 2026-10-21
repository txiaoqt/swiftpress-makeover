BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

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

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000195001','Lamination Branch 195','QA 195',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000195001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000195011','authenticated','authenticated','lamination-195@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-4000-8000-000000195011','Lamination Customer 195','customer',NULL,true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000195101','00000000-0000-4000-8000-000000195001','00000000-0000-4000-8000-000000195011','bw_print','registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000195201','00000000-0000-4000-8000-000000195101',1,'registered','mixed-195.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/195/mixed.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000195301','00000000-0000-4000-8000-000000195201','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000195301',v.page_number,t.id,t.tier_code,t.display_name,false,v.coverage,0,v.payload
FROM (VALUES(1,'bw_minimum',5::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10}'::jsonb),(2,'bw_blank',0::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0}'::jsonb)) v(page_number,tier_code,coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=v.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195011","role":"authenticated"}',true);
SET LOCAL statement_timeout='3s';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-4000-8000-000000195101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-4000-8000-000000195201","page_number":2,"quantity":2}]'::jsonb)$$,'22023','SwiftPress B&W Lamination targets must be printable pages','actual blank target rejects promptly');
SELECT lives_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-4000-8000-000000195101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-4000-8000-000000195201","page_number":1,"quantity":2}]'::jsonb)$$,'registered printable target succeeds promptly');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id='00000000-0000-4000-8000-000000195101' AND finishing_code='lamination'),2,'registered Lamination quantity persists');
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000195101','lamination',1,'00000000-0000-4000-8000-000000195201',3)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing page evidence fails closed promptly');
UPDATE public.file_page_analyses SET analysis_payload=analysis_payload-'is_blank' WHERE file_analysis_id='00000000-0000-4000-8000-000000195301' AND page_number=1;
SELECT throws_ok($$UPDATE public.submission_finishing_items SET target_page_number=1 WHERE submission_id='00000000-0000-4000-8000-000000195101' AND finishing_code='lamination'$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing boolean evidence fails closed promptly');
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
  FROM public.create_guest_session('00000000-0000-4000-8000-000000195001');
  v_bw:=public.create_guest_submission(v_session,v_token,'bw_print');
  v_colored:=public.create_guest_submission(v_session,v_token,'colored_print');
  PERFORM set_config('swiftpress.test195_guest_session',v_session::text,true);
  PERFORM set_config('swiftpress.test195_guest_token',v_token,true);
  PERFORM set_config('swiftpress.test195_guest_bw',v_bw::text,true);
  PERFORM set_config('swiftpress.test195_guest_colored',v_colored::text,true);
END;
$guest_context$;
RESET ROLE;

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES
('00000000-0000-4000-8000-000000195202',current_setting('swiftpress.test195_guest_bw')::uuid,1,'walk_in_temporary','guest-bw-195.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','walk-in/195/bw',2,'valid'),
('00000000-0000-4000-8000-000000195203',current_setting('swiftpress.test195_guest_colored')::uuid,1,'walk_in_temporary','guest-colored-195.pdf','application/pdf','pdf',1024,repeat('c',64),repeat('c',64),'order-files','walk-in/195/colored',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES
('00000000-0000-4000-8000-000000195302','00000000-0000-4000-8000-000000195202','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now()),
('00000000-0000-4000-8000-000000195303','00000000-0000-4000-8000-000000195203','colored_print','completed','colored-printable-color-v5',2,'{"algorithm_version":"colored-printable-color-v5"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000195302',v.page_number,t.id,t.tier_code,t.display_name,false,v.coverage,0,v.payload
FROM (VALUES(1,'bw_minimum',5::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10}'::jsonb),(2,'bw_blank',0::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0}'::jsonb)) v(page_number,tier_code,coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=v.tier_code;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000195303',v.page_number,t.id,t.tier_code,t.display_name,false,v.black_coverage,v.colored_coverage,v.pricing_coverage,v.payload
FROM (VALUES
  (1,'colored_minimum',2::numeric,2::numeric,10::numeric,'{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","is_blank":false,"commercial_coverage_pct":10,"colored_pricing_coverage_pct":10,"color_detection_state":"DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'colored_blank',0::numeric,0::numeric,0::numeric,'{"algorithm_version":"colored-printable-color-v5","page_classification":"BLANK","pricing_family":"blank","is_blank":true,"commercial_coverage_pct":0,"colored_pricing_coverage_pct":0,"color_detection_state":"NOT_DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) v(page_number,tier_code,black_coverage,colored_coverage,pricing_coverage,payload)
JOIN public.coverage_tiers t ON t.service_code='colored_print' AND t.tier_code=v.tier_code;

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195202","page_number":2,"quantity":1}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_bw')),'22023','SwiftPress B&W Lamination targets must be printable pages','Guest actual blank target rejects promptly');
SELECT lives_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195202","page_number":1,"quantity":1}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_bw')),'Guest printable B&W target succeeds promptly');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test195_guest_bw')::uuid AND finishing_code='lamination'),1,'Guest valid B&W Lamination quantity persists');

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195202","page_number":1,"quantity":0}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','zero Lamination quantity is rejected');
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195202","page_number":1,"quantity":-1}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','negative Lamination quantity is rejected');
SELECT throws_ok(format('SELECT public.set_guest_bw_print_configuration(%L,%L,%L,''a4'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195202","page_number":1,"quantity":3}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_bw')),'22023','SwiftPress B&W Lamination quantity is invalid','Lamination quantity above Copies is rejected');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test195_guest_bw')::uuid AND finishing_code='lamination'),1,'rejected quantities leave the valid target unchanged');

UPDATE public.file_analyses SET status='queued' WHERE id='00000000-0000-4000-8000-000000195302';
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000195101','lamination',1,'00000000-0000-4000-8000-000000195202',1)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','cross-submission target with stale analysis fails closed');
UPDATE public.file_analyses SET status='completed' WHERE id='00000000-0000-4000-8000-000000195302';
SELECT throws_ok($$INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) VALUES('00000000-0000-4000-8000-000000195101','lamination',1,'00000000-0000-4000-8000-000000195202',1)$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','cross-submission target fails closed even with completed evidence');
UPDATE public.file_analyses SET status='queued' WHERE id='00000000-0000-4000-8000-000000195301';
SELECT throws_ok($$UPDATE public.submission_finishing_items SET target_page_number=1 WHERE submission_id='00000000-0000-4000-8000-000000195101' AND finishing_code='lamination'$$,'55000','SwiftPress B&W Lamination target analysis is unavailable','missing completed B&W analysis fails closed');
UPDATE public.file_analyses SET status='completed' WHERE id='00000000-0000-4000-8000-000000195301';

SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195203","page_number":2,"quantity":1}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'22023','SwiftPress Colored Lamination targets must be printable pages','Guest Colored blank target is rejected');
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''lamination'',NULL,''[{"file_id":"00000000-0000-4000-8000-000000195203","page_number":1,"quantity":2}]''::jsonb)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'Guest Colored printable target persists through canonical configuration');
RESET ROLE;
SELECT is((SELECT quantity FROM public.submission_finishing_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND finishing_code='lamination'),2,'Guest Colored Lamination quantity persists');
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'Guest Colored canonical cost calculation succeeds');
RESET ROLE;
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),60::numeric,'authoritative Lamination cost is PHP 30 times two targeted units');
SELECT ok((SELECT total_amount=coalesce(subtotal_amount,0)+coalesce(finishing_amount,0)+coalesce(addon_amount,0) FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),'Guest Colored total remains authoritative sum');
SELECT ok(NOT has_table_privilege('service_role','public.file_analyses','SELECT') AND NOT has_table_privilege('authenticated','public.file_analyses','SELECT'),'Guest configuration does not add direct analysis-table reads');





-- All constants below are isolated synthetic test data, never production calibration.
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN CASE WHEN to_regclass('public.staff_notifications') IS NULL THEN 40 ELSE 41 END
 ELSE -1 END)::bigint,'correction tables remain with two MR04 transfer tables');
SELECT ok('system_adjustment'=ANY(enum_range(NULL::public.inventory_transaction_type)::text[]),'System audit enum is installed');
SELECT ok(ARRAY['bottle','pack','cartridge']::text[] <@ enum_range(NULL::public.inventory_unit)::text[],'package-unit schema capability is installed');
SELECT ok(ARRAY['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short']::text[] <@ enum_range(NULL::public.cost_item_type)::text[],'all six exact cost labels are installed');
SELECT ok('folder'=ANY(enum_range(NULL::public.cost_item_type)::text[]),'historical Folder cost identity remains valid');
SELECT ok(NOT (SELECT is_active FROM public.finishing_options WHERE code='folder'),'generic Folder is inactive for new selections');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('binding_material','staple_piece') AND is_active),'Binding Material and Staple stock are retired without deletion');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('binding_material','staple_piece')),2::bigint,'retired inventory rows are retained');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('binding_material','staple_piece') AND r.is_active),'retired stock rules are inactive');
SELECT ok((SELECT is_active FROM public.finishing_options WHERE code='staple'),'Staple remains a finishing option');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_usage_rules WHERE service_code='book_binding' AND consumption_basis='per_printed_page' AND is_active),'Book Binding actual paper rules remain active');
SELECT ok((SELECT base_unit='sheet' AND reporting_unit='ream' AND units_per_reporting_unit=100 FROM public.inventory_items WHERE code='lamination_unit'),'Lamination uses the approved sheet/ream/100 initial conversion');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE base_unit='cartridge' AND is_active),'cartridge support creates no active invented SKU');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND base_unit='milliliter' AND reporting_unit IS NULL AND NOT is_active AND is_provisional),4::bigint,'physical ink is prepared inert and uncalibrated');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND b.quantity_on_hand<>0),'no physical opening stock is fabricated');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.formula_parameters ? 'ml_per_coverage_equivalent'),'no calibration is fabricated');
SELECT ok((SELECT bool_and(NOT (rolcanlogin OR rolinherit OR rolsuper OR rolbypassrls OR rolcreatedb OR rolcreaterole OR rolreplication)) FROM pg_roles WHERE rolname='swiftpress_inventory_finishing_owner'),'new internal owner is safe NOLOGIN');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE (roleid='swiftpress_inventory_finishing_owner'::regrole OR member='swiftpress_inventory_finishing_owner'::regrole) AND (inherit_option OR set_option)),'internal owner has no persistent memberships');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_normalize_whole_stock()','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_normalize_whole_stock()','EXECUTE'),'normalization is not an ordinary authenticated or service-role mutation');
SELECT ok(NOT has_function_privilege('anon','public.configure_super_admin_physical_ink_cutover(jsonb,jsonb,uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.configure_super_admin_physical_ink_cutover(jsonb,jsonb,uuid)','EXECUTE'),'cutover is unavailable to anonymous/gateway callers');
SELECT ok(NOT has_table_privilege('authenticated','public.branch_inventory','UPDATE') AND NOT has_table_privilege('authenticated','public.inventory_items','UPDATE') AND NOT has_table_privilege('authenticated','public.inventory_usage_rules','UPDATE') AND NOT has_table_privilege('authenticated','public.inventory_transactions','INSERT'),'browser still has no direct stock/configuration writes');

ALTER TABLE public.profiles DISABLE TRIGGER USER;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000195012','authenticated','authenticated','inventory195-admin@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000195013','authenticated','authenticated','inventory195-super@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000195012','Test195 Branch Admin','branch_admin','00000000-0000-4000-8000-000000195001',true),
('00000000-0000-4000-8000-000000195013','Test195 Super Admin','super_admin',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.configure_super_admin_physical_ink_cutover('{}','[]','00000000-0000-4000-8000-000000195901')$$,'42501','Active Super Admin required','Branch Admin cannot configure physical ink');
 SELECT throws_ok($$SELECT public.restock_branch_inventory((SELECT inventory_item_id FROM jsonb_to_recordset(public.get_branch_inventory()) i(inventory_item_id uuid,code text) WHERE code='lamination_unit'),0.5,'00000000-0000-4000-8000-000000195902',NULL)$$,'42501',NULL::text,'Branch Admin legacy restock is denied');
 SELECT throws_ok($$SELECT public.adjust_branch_inventory((SELECT inventory_item_id FROM jsonb_to_recordset(public.get_branch_inventory()) i(inventory_item_id uuid,code text) WHERE code='lamination_unit'),-0.5,'00000000-0000-4000-8000-000000195903','reason')$$,'42501',NULL::text,'Branch Admin legacy adjustment is denied');
RESET ROLE;

-- No ledger may be invented for an existing nonzero whole-contract stock balance.
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT USAGE ON SCHEMA extensions TO swiftpress_inventory_finishing_owner;
UPDATE public.branch_inventory SET quantity_on_hand=10.0009 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT throws_ok('SELECT public.swiftpress_normalize_whole_stock()','P0001','Nonzero inventory balance without ledger for 00000000-0000-4000-8000-000000195001 / lamination_unit','nonzero stock without ledger fails with deterministic branch/item evidence');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),10.0009::numeric,'missing-ledger failure preserves quantity');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),'missing-ledger failure creates neither System movement nor fake provenance');
UPDATE public.branch_inventory SET quantity_on_hand=0,minimum_threshold=2.5 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_whole_stock()','zero stock without ledger allows threshold-only normalization');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=0 AND minimum_threshold=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')) AND NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),'threshold-only change creates no inventory movement');

UPDATE public.branch_inventory SET quantity_on_hand=10,minimum_threshold=2.5 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_whole_stock()','whole nonzero stock without ledger permits threshold-only normalization');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=10 AND minimum_threshold=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')) AND NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),'whole nonzero threshold correction preserves quantity and creates no ledger');
UPDATE public.branch_inventory SET quantity_on_hand=0 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');

-- A real legacy fractional ledger followed by the migration's protected reconciler.
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason)
SELECT '00000000-0000-4000-8000-000000195001',id,'manual_restock',0,10006.0002,10006.0002,'00000000-0000-4000-8000-000000195012','195-legacy-fraction','Historical legacy input' FROM public.inventory_items WHERE code='lamination_unit';
UPDATE public.branch_inventory SET quantity_on_hand=10006.0002,minimum_threshold=2.5 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT USAGE ON SCHEMA extensions TO swiftpress_inventory_finishing_owner;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_whole_stock()','approved fractional whole stock normalizes');
SELECT is(public.swiftpress_physical_ink_model(),false,'legacy yield is authoritative before explicit cutover');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=10006 AND minimum_threshold=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),'normalization floors balance and ceils threshold');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions WHERE transaction_type='system_adjustment' AND quantity_before=10006.0002 AND quantity_delta=-0.0002 AND quantity_after=10006 AND performed_by IS NULL AND order_id IS NULL AND release_record_id IS NULL AND metadata->>'operation'='fractional_normalization' AND metadata ? 'discarded_fractional_residue'),'normalization appends exact truthful System reconciliation');
UPDATE public.branch_inventory SET quantity_on_hand=10006.5 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT throws_ok('SELECT public.swiftpress_normalize_whole_stock()','P0001',NULL::text,'an inconsistent latest ledger fails rather than hiding history');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=10006 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
UPDATE public.branch_inventory SET quantity_on_hand=10007,minimum_threshold=2.5 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_whole_stock()','threshold-only normalization ignores mismatched ledger when quantity is whole');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=10006 WHERE branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_whole_stock()','consistent threshold-only normalization succeeds without a stock movement');
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;

SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE transaction_type='system_adjustment' AND branch_id='00000000-0000-4000-8000-000000195001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit')),1::bigint,'fractional normalization creates exactly one System reconciliation');
SELECT ok(position('pg_advisory_xact_lock_shared(' IN pg_get_functiondef('public.swiftpress_physical_ink_model()'::regprocedure))>0 AND position('pg_advisory_xact_lock(' IN pg_get_functiondef('public.swiftpress_physical_ink_model()'::regprocedure))=0,'release model inspection uses shared advisory lock');
SELECT ok(position('pg_advisory_xact_lock(' IN pg_get_functiondef('public.configure_super_admin_physical_ink_cutover(jsonb,jsonb,uuid)'::regprocedure))>0,'cutover retains exclusive advisory lock');
-- PostgreSQL allows a backend holding exclusive to acquire shared on the same key.
SET LOCAL statement_timeout='5s';
SELECT pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_physical_ink_model()','exclusive holder can inspect shared model without self-blocking');
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
SET LOCAL statement_timeout=0;

-- Six variants begin at zero and remain distinct from disabled configuration.
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE i.code IN ('folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') AND b.quantity_on_hand<>0),'six physical finishing items have no fabricated opening stock');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''folder_long'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'23514','Finishing is OUT OF STOCK','active zero-stock size rejects authoritatively');
RESET ROLE;
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
 SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000195001',(x->>'id')::uuid,'piece',10,gen_random_uuid(),'Physical delivery fixture') FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code' IN ('folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short');
RESET ROLE;

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=7 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='folder_long'),'folder_long has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='folder_long'),'folder_long uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''folder_long'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'folder_long selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'folder_long calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='folder_long' AND quantity=2 AND unit_amount=7 AND line_amount=14 AND description='Folder - Long'),'folder_long exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),14::numeric,'folder_long contributes its complete finishing amount');

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=6 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='folder_short'),'folder_short has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='folder_short'),'folder_short uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''folder_short'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'folder_short selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'folder_short calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='folder_short' AND quantity=2 AND unit_amount=6 AND line_amount=12 AND description='Folder - Short'),'folder_short exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),12::numeric,'folder_short contributes its complete finishing amount');

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=5 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='expanding_envelope_long'),'expanding_envelope_long has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='expanding_envelope_long'),'expanding_envelope_long uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''expanding_envelope_long'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'expanding_envelope_long selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'expanding_envelope_long calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='expanding_envelope_long' AND quantity=2 AND unit_amount=5 AND line_amount=10 AND description='Expanding Envelope - Long'),'expanding_envelope_long exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),10::numeric,'expanding_envelope_long contributes its complete finishing amount');

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=4 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='expanding_envelope_short'),'expanding_envelope_short has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='expanding_envelope_short'),'expanding_envelope_short uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''expanding_envelope_short'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'expanding_envelope_short selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'expanding_envelope_short calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='expanding_envelope_short' AND quantity=2 AND unit_amount=4 AND line_amount=8 AND description='Expanding Envelope - Short'),'expanding_envelope_short exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),8::numeric,'expanding_envelope_short contributes its complete finishing amount');

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=5 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='brown_envelope_long'),'brown_envelope_long has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='brown_envelope_long'),'brown_envelope_long uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''brown_envelope_long'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'brown_envelope_long selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'brown_envelope_long calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='brown_envelope_long' AND quantity=2 AND unit_amount=5 AND line_amount=10 AND description='Brown Envelope - Long'),'brown_envelope_long exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),10::numeric,'brown_envelope_long contributes its complete finishing amount');

SELECT ok((SELECT f.is_active AND f.charging_basis='manual_quantity' AND r.amount=4 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code='brown_envelope_short'),'brown_envelope_short has the approved exact active rate');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1 AND default_minimum_threshold=1 FROM public.inventory_items WHERE code='brown_envelope_short'),'brown_envelope_short uses physical pieces and neutral package semantics');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''brown_envelope_short'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'brown_envelope_short selected as two physical pieces');
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L,%L,%L)',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'brown_envelope_short calculates through the current cost engine');
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=current_setting('swiftpress.test195_guest_colored')::uuid AND item_type='brown_envelope_short' AND quantity=2 AND unit_amount=4 AND line_amount=8 AND description='Brown Envelope - Short'),'brown_envelope_short exact cost identity, quantity and description');
SELECT is((SELECT finishing_amount FROM public.order_submissions WHERE id=current_setting('swiftpress.test195_guest_colored')::uuid),8::numeric,'brown_envelope_short contributes its complete finishing amount');

UPDATE public.finishing_options SET is_active=false WHERE code='folder_long';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''folder_long'',2,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'22023','Finishing is NOT AVAILABLE','disabled size is NOT AVAILABLE rather than OUT OF STOCK');
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L,%L,%L,''a4'',NULL,2,''staple'',NULL,''[]'')',current_setting('swiftpress.test195_guest_session'),current_setting('swiftpress.test195_guest_token'),current_setting('swiftpress.test195_guest_colored')),'Staple configuration requires no stock');
RESET ROLE;
UPDATE public.finishing_options SET is_active=true WHERE code='folder_long';

-- Incomplete physical configuration must roll back without retiring the legacy model.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.configure_super_admin_physical_ink_cutover('{}','[]','00000000-0000-4000-8000-000000195904')$$,'22023',NULL::text,'incomplete physical cutover rejects');
RESET ROLE;
SELECT ok((SELECT bool_and(is_active) FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield')),'failed cutover leaves legacy yield active');
CREATE TEMP TABLE ink_195_configuration AS SELECT jsonb_build_object(
'black_ink',jsonb_build_object('container_type','bottle','capacity_ml',100,'minimum_threshold_ml',10),
'cyan_ink',jsonb_build_object('container_type','bottle','capacity_ml',100,'minimum_threshold_ml',10),
'magenta_ink',jsonb_build_object('container_type','bottle','capacity_ml',100,'minimum_threshold_ml',10),
'yellow_ink',jsonb_build_object('container_type','bottle','capacity_ml',100,'minimum_threshold_ml',10),
'black_ml_per_coverage_equivalent',0.25,'equal_cmy_ml_per_channel_coverage_equivalent',0.5,
'book_binding_medium_ml_per_page',0.6,'photo_ml_per_piece',(SELECT jsonb_object_agg(size_code,jsonb_build_object('black_ink',0.1,'cyan_ink',0.2,'magenta_ink',0.3,'yellow_ink',0.4)) FROM (VALUES('1x1'),('2x2'),('passport'),('loose_cute'),('loose_wallet'),('loose_3r'),('loose_4r'),('loose_5r'),('loose_8r')) sizes(size_code))) configuration,
(SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',100,'cyan_ink',100,'magenta_ink',100,'yellow_ink',100)) FROM public.branches) openings;
GRANT SELECT ON ink_195_configuration TO authenticated;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.configure_super_admin_physical_ink_cutover(configuration,openings,'00000000-0000-4000-8000-000000195905') FROM ink_195_configuration$$,'complete explicit physical cutover succeeds atomically');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND is_active AND base_unit='milliliter' AND reporting_unit='bottle' AND units_per_reporting_unit=100),4::bigint,'all four physical bottle conversions activate together');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield') AND is_active),'legacy page-yield items retire after cutover');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield') AND base_unit='page_yield_unit'),2::bigint,'legacy yield identity and rows remain');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND (quantity_on_hand<>100 OR minimum_threshold<>10)),'physical balances and explicit safety thresholds are applied');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE metadata->>'source'='physical_ink_cutover' AND (transaction_type<>'system_adjustment' OR performed_by IS NOT NULL OR order_id IS NOT NULL OR release_record_id IS NOT NULL OR quantity_before<>0 OR quantity_after<>100 OR metadata->>'provisional'<>'true')),'physical opening movements are non-human System rows');
SELECT is((SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active),13::bigint,'Standard ink retains five B&W/Colored rules and adds four each for Book Binding and Photo');
SELECT is((SELECT count(DISTINCT r.formula_parameters->>'minimum_ml') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='colored_print'),1::bigint,'C/M/Y share one coherent equal per-channel calibration');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.service_code='colored_print' AND (r.formula_parameters->>'provisional'<>'true' OR r.formula_parameters->>'allocation'<>'equal_cmyk_quarters')),'color calibration records the provisional estimation policy');
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT is(public.swiftpress_physical_ink_model(),true,'complete physical model is authoritative after cutover');
RESET ROLE;

-- Construct current registered service evidence, price through the real engine,
-- then exercise protected release. Fixture trigger suspension is rollback-only.
CREATE FUNCTION pg_temp.inventory195_ready_order(p_code text,p_service text DEFAULT 'colored_print') RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); fid uuid:=gen_random_uuid(); aid uuid:=gen_random_uuid(); oid uuid:=gen_random_uuid(); amount numeric; snapshot jsonb;
BEGIN
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.order_files DISABLE TRIGGER USER;
ALTER TABLE public.file_analyses DISABLE TRIGGER USER;
ALTER TABLE public.file_page_analyses DISABLE TRIGGER USER;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES(sid,'00000000-0000-4000-8000-000000195001','00000000-0000-4000-8000-000000195011',p_service,'registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files SELECT (jsonb_populate_record(NULL::public.order_files,to_jsonb(f)||jsonb_build_object('id',fid,'submission_id',sid,'order_id',NULL,'storage_scope','registered','original_object_path','test/195/'||fid,'deleted_at',NULL))).* FROM public.order_files f WHERE id=CASE WHEN p_service='bw_print' THEN '00000000-0000-4000-8000-000000195202'::uuid ELSE '00000000-0000-4000-8000-000000195203'::uuid END;
INSERT INTO public.file_analyses SELECT (jsonb_populate_record(NULL::public.file_analyses,to_jsonb(a)||jsonb_build_object('id',aid,'file_id',fid))).* FROM public.file_analyses a WHERE id=CASE WHEN p_service='bw_print' THEN '00000000-0000-4000-8000-000000195302'::uuid ELSE '00000000-0000-4000-8000-000000195303'::uuid END;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload) SELECT aid,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload FROM public.file_page_analyses WHERE file_analysis_id=CASE WHEN p_service='bw_print' THEN '00000000-0000-4000-8000-000000195302'::uuid ELSE '00000000-0000-4000-8000-000000195303'::uuid END;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.order_files ENABLE TRIGGER USER;
ALTER TABLE public.file_analyses ENABLE TRIGGER USER;
ALTER TABLE public.file_page_analyses ENABLE TRIGGER USER;
PERFORM set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195011","role":"authenticated"}',true);
IF p_service='bw_print' THEN
PERFORM public.set_registered_customer_bw_print_configuration(sid,'a4',2,p_code,NULL,'[]');
PERFORM public.calculate_registered_customer_bw_print_cost(sid);
ELSE
PERFORM public.set_registered_customer_colored_print_configuration(sid,'a4',NULL,2,p_code,2,'[]');
PERFORM public.calculate_registered_customer_colored_print_cost(sid);
END IF;
SELECT total_amount,calculation_snapshot INTO amount,snapshot FROM public.order_submissions WHERE id=sid;
snapshot:=snapshot||jsonb_build_object('locked_at',now(),'locked_total_amount',amount);
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.order_files DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
UPDATE public.order_submissions SET configuration_locked_at=now(),calculation_snapshot=snapshot WHERE id=sid;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
VALUES(oid,'INV195-'||oid,sid,'00000000-0000-4000-8000-000000195001','00000000-0000-4000-8000-000000195011',p_service,'registered','ready_for_claiming','standard',2,'a4',2,amount,CASE WHEN p_service='bw_print' THEN 'B&W Print' ELSE 'Colored Print' END,snapshot,now(),now(),now());
UPDATE public.order_files SET order_id=oid WHERE id=fid;
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,'00000000-0000-4000-8000-000000195001','cash','successful',amount,'195-payment:'||oid,now());
INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test-encrypted-placeholder',repeat('f',64));
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.order_files ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
PERFORM set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195012","role":"authenticated"}',true);
RETURN oid;
END $f$;
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
 SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000195001',(x->>'id')::uuid,'sheet',100,gen_random_uuid(),'Paper fixture for protected release','increase') FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='a4_bond_paper';
RESET ROLE;
CREATE TEMP TABLE release_195_orders(code text,order_id uuid);

INSERT INTO release_195_orders VALUES('folder_long',pg_temp.inventory195_ready_order('folder_long'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='folder_long')),'folder_long protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code='folder_long' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'folder_long release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'folder_long release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'folder_long actual-color release uses no retired Staple or mixed legacy ink deduction');

INSERT INTO release_195_orders VALUES('folder_short',pg_temp.inventory195_ready_order('folder_short'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='folder_short')),'folder_short protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_short') AND i.code='folder_short' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'folder_short release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_short') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'folder_short release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_short') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'folder_short actual-color release uses no retired Staple or mixed legacy ink deduction');

INSERT INTO release_195_orders VALUES('expanding_envelope_long',pg_temp.inventory195_ready_order('expanding_envelope_long'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_long')),'expanding_envelope_long protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_long') AND i.code='expanding_envelope_long' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'expanding_envelope_long release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_long') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'expanding_envelope_long release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_long') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'expanding_envelope_long actual-color release uses no retired Staple or mixed legacy ink deduction');

INSERT INTO release_195_orders VALUES('expanding_envelope_short',pg_temp.inventory195_ready_order('expanding_envelope_short'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_short')),'expanding_envelope_short protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_short') AND i.code='expanding_envelope_short' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'expanding_envelope_short release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_short') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'expanding_envelope_short release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='expanding_envelope_short') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'expanding_envelope_short actual-color release uses no retired Staple or mixed legacy ink deduction');

INSERT INTO release_195_orders VALUES('brown_envelope_long',pg_temp.inventory195_ready_order('brown_envelope_long'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_long')),'brown_envelope_long protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_long') AND i.code='brown_envelope_long' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'brown_envelope_long release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_long') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'brown_envelope_long release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_long') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'brown_envelope_long actual-color release uses no retired Staple or mixed legacy ink deduction');

INSERT INTO release_195_orders VALUES('brown_envelope_short',pg_temp.inventory195_ready_order('brown_envelope_short'));
SELECT lives_ok(format('SELECT public.release_colored_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_short')),'brown_envelope_short protected release succeeds');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_short') AND i.code='brown_envelope_short' AND t.quantity_delta=-2 AND t.transaction_type='automatic_deduction'),'brown_envelope_short release deducts exactly selected pieces, without copy multiplication');
SELECT is((SELECT count(*) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_short') AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND t.quantity_delta=-1 AND t.metadata->>'provisional'='true'),4::bigint,'brown_envelope_short release deducts equal provisional K/C/M/Y estimates');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='brown_envelope_short') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield')),'brown_envelope_short actual-color release uses no retired Staple or mixed legacy ink deduction');


-- Complete the trusted V8 test payload; analyzer source is untouched.
UPDATE public.file_page_analyses SET analysis_payload=analysis_payload||jsonb_build_object('visual_content_union_pct',0,'visual_content_state','NOT_DETECTED','visual_surcharge_tier',NULL,'visual_only',false,'logo_coverage_pct',0,'logo_state','NOT_DETECTED') WHERE file_analysis_id='00000000-0000-4000-8000-000000195302';
INSERT INTO release_195_orders VALUES('black_calibration',pg_temp.inventory195_ready_order('staple','bw_print'));
SELECT lives_ok(format('SELECT public.release_bw_print_order(%L,''123456'',''pin_entry'')',(SELECT order_id FROM release_195_orders WHERE code='black_calibration')),'configured Black calibration releases B&W with Staple and no Staple stock');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='black_calibration') AND i.code='black_ink' AND t.quantity_delta=-0.5 AND t.metadata->>'provisional'='true'),'physical Black uses fixed Minimum tier custom estimate and preserves decimal consumption');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='black_calibration') AND i.code IN ('staple_piece','black_toner_yield','colored_toner_yield','cyan_ink','magenta_ink','yellow_ink')),'B&W Staple release uses neither retired Staple nor mixed ink models');

SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code IN ('bw_print','colored_print') AND (r.formula_parameters->>'model'<>'v5_tiered_physical' OR r.formula_parameters->>'allocation' IS DISTINCT FROM CASE WHEN r.service_code='bw_print' THEN 'black_only' ELSE 'equal_cmyk_quarters' END)),'Black rules identify V5 Black-only and actual-color equal CMYK policies');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='black_calibration') AND i.code='black_ink' AND t.metadata->>'ink_model'='v5_tiered_physical' AND t.metadata->>'provisional'='true' AND t.metadata->>'color_policy'='black_only' AND t.metadata->'provenance'->>'source'='custom'),'Black release metadata identifies V5 custom estimate');
SELECT is((SELECT count(DISTINCT i.code) FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND t.metadata->>'color_policy'='equal_cmyk_quarters' AND t.metadata->>'ink_model'='v5_tiered_physical' AND t.metadata->>'provisional'='true' AND t.quantity_delta=-1),3::bigint,'each C/M/Y release has equal deductions and the equal-CMY policy');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code='a4_bond_paper') AND NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id IN (SELECT order_id FROM release_195_orders) AND i.code='a4_bond_paper' AND (t.metadata ? 'ink_model' OR t.metadata ? 'color_policy' OR t.metadata ? 'estimation_policy' OR t.metadata ? 'provisional')),'paper metadata contains no physical ink claims');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM release_195_orders WHERE code='folder_long') AND i.code='folder_long') AND NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id IN (SELECT order_id FROM release_195_orders) AND i.code='folder_long' AND (t.metadata ? 'ink_model' OR t.metadata ? 'color_policy' OR t.metadata ? 'estimation_policy' OR t.metadata ? 'provisional')),'physical finishing metadata contains no physical ink claims');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='public'::regnamespace AND p.proname IN ('release_bw_print_order','release_colored_print_order') AND ((SELECT count(*) FROM regexp_matches(p.prosrc,'''ink_model''','g'))<>2 OR (SELECT count(*) FROM regexp_matches(p.prosrc,'''color_policy''','g'))<>1 OR (SELECT count(*) FROM regexp_matches(p.prosrc,'''provisional''','g'))<>1)),'release function sources construct each physical ink semantic key once, with a separate legacy model');

-- Black starts at 100 mL: six ACTUAL_COLOR releases deduct 1 each, then B&W deducts 0.5.
SELECT is((SELECT b.quantity_on_hand FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE i.code='black_ink' AND b.branch_id=(SELECT branch_id FROM public.orders WHERE id=(SELECT order_id FROM release_195_orders WHERE code='black_calibration'))),93.5::numeric,'legitimate automatic decimal physical ink balance is preserved');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.vw_inventory_movement WHERE net_movement<>manual_restock+manual_adjustment+system_adjustment-automatic_consumption),'movement view reconciles System openings and automatic consumption');

UPDATE public.inventory_usage_rules SET is_active=false WHERE inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='cyan_ink');
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT throws_ok('SELECT public.swiftpress_physical_ink_model()','55000','Incomplete physical ink configuration','partial physical configuration fails closed');
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43::bigint,'complete correction coexists with two MR04 transfer tables');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('folder_long',true,false)$$,'Super Admin can independently deactivate folder_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('folder_long',false,true)$$,'Super Admin can independently reactivate folder_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('folder_short',true,false)$$,'Super Admin can independently deactivate folder_short');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('folder_short',false,true)$$,'Super Admin can independently reactivate folder_short');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('expanding_envelope_long',true,false)$$,'Super Admin can independently deactivate expanding_envelope_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('expanding_envelope_long',false,true)$$,'Super Admin can independently reactivate expanding_envelope_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('expanding_envelope_short',true,false)$$,'Super Admin can independently deactivate expanding_envelope_short');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('expanding_envelope_short',false,true)$$,'Super Admin can independently reactivate expanding_envelope_short');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('brown_envelope_long',true,false)$$,'Super Admin can independently deactivate brown_envelope_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('brown_envelope_long',false,true)$$,'Super Admin can independently reactivate brown_envelope_long');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('brown_envelope_short',true,false)$$,'Super Admin can independently deactivate brown_envelope_short');
SELECT lives_ok($$SELECT public.set_super_admin_finishing_active('brown_envelope_short',false,true)$$,'Super Admin can independently reactivate brown_envelope_short');
SELECT throws_ok($$SELECT public.set_super_admin_finishing_active('folder',false,true)$$,'22023','Historical generic Folder cannot be activated for new selections','generic Folder remains historical after Super Admin request');
RESET ROLE;
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) SELECT '00000000-0000-4000-8000-000000195001',id,'system_adjustment',0,1,1,'195-invalid-actor','00000000-0000-4000-8000-000000195012',NULL,NULL,'reason','{"source":"test195"}' FROM public.inventory_items WHERE code='lamination_unit'$$,'23514',NULL::text,'System rejects actor without fabricated authority');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) SELECT '00000000-0000-4000-8000-000000195001',id,'system_adjustment',0,1,1,'195-invalid-order',NULL,(SELECT order_id FROM release_195_orders LIMIT 1),NULL,'reason','{"source":"test195"}' FROM public.inventory_items WHERE code='lamination_unit'$$,'23514',NULL::text,'System rejects order without fabricated authority');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) SELECT '00000000-0000-4000-8000-000000195001',id,'system_adjustment',0,1,1,'195-invalid-release',NULL,NULL,(SELECT id FROM public.release_records WHERE order_id=(SELECT order_id FROM release_195_orders LIMIT 1)),'reason','{"source":"test195"}' FROM public.inventory_items WHERE code='lamination_unit'$$,'23514',NULL::text,'System rejects release without fabricated authority');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) SELECT '00000000-0000-4000-8000-000000195001',id,'system_adjustment',0,1,1,'195-invalid-blank_reason',NULL,NULL,NULL,'  ','{"source":"test195"}' FROM public.inventory_items WHERE code='lamination_unit'$$,'23514',NULL::text,'System rejects blank_reason without fabricated authority');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) SELECT '00000000-0000-4000-8000-000000195001',id,'system_adjustment',0,1,1,'195-invalid-empty_metadata',NULL,NULL,NULL,'reason','{}' FROM public.inventory_items WHERE code='lamination_unit'$$,'23514',NULL::text,'System rejects empty_metadata without fabricated authority');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('swiftpress_finishing_availability','swiftpress_validate_finishing_selection','swiftpress_require_finishing_inventory','swiftpress_physical_ink_model','swiftpress_normalize_whole_stock','configure_super_admin_physical_ink_cutover') AND (NOT prosecdef OR pg_get_userbyid(proowner)<>'swiftpress_inventory_finishing_owner' OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])),'every new protected function retains isolated owner and exact safe search path');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000195013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000195001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='lamination_unit'),'ream',0.5,gen_random_uuid(),NULL)$$,'22023',NULL::text,'authorized Super Admin fractional selected restock rejects');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000195001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='lamination_unit'),-0.5,gen_random_uuid()::text,'reason')$$,'22023',NULL::text,'authorized Super Admin fractional Base adjustment rejects');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
