BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

INSERT INTO public.branches(id,name,address,is_active)
VALUES ('00000000-0000-4000-8000-000000209001','V6 disposable branch','Test 209',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000209001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('00000000-0000-4000-8000-000000209011','authenticated','authenticated','v6-owner@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES ('00000000-0000-4000-8000-000000209011','V6 owner','customer',true);

CREATE TEMP TABLE v6_cases(kind text PRIMARY KEY,submission_id uuid,file_id uuid,analysis_id uuid,payload jsonb,tier_code text,session_id uuid,access_token text);
INSERT INTO v6_cases(kind,submission_id,file_id,analysis_id,tier_code,payload) VALUES
('registered_color','00000000-0000-4000-8000-000000209101','00000000-0000-4000-8000-000000209201','00000000-0000-4000-8000-000000209301','colored_quarter',
 '{"algorithm_version":"colored-printable-color-v6","page_classification":"ACTUAL_COLOR","color_detection_state":"DETECTED","is_blank":false,"pricing_family":"colored","commercial_coverage_pct":15,"colored_coverage_pct":15,"colored_pricing_coverage_pct":20,"colored_tier_code":"colored_quarter","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_state":"NOT_DETECTED","logo_coverage_pct":0,"evidence":{"pricing_qualifying_pixel_count":150,"excluded_native_near_black_text_pixel_count":50,"exact_white_pixel_count":800,"commercial_non_white_pixel_count":200,"commercial_render_pixel_count":1000}}'),
('registered_mono','00000000-0000-4000-8000-000000209102','00000000-0000-4000-8000-000000209202','00000000-0000-4000-8000-000000209302','colored_quarter',
 '{"algorithm_version":"colored-printable-color-v6","page_classification":"MONOCHROME","color_detection_state":"NOT_DETECTED","is_blank":false,"pricing_family":"bw","commercial_coverage_pct":35,"colored_coverage_pct":0,"colored_pricing_coverage_pct":20,"colored_tier_code":"colored_quarter","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_state":"NOT_DETECTED","logo_coverage_pct":0,"evidence":{"pricing_qualifying_pixel_count":0,"excluded_native_near_black_text_pixel_count":200,"exact_white_pixel_count":800,"commercial_non_white_pixel_count":200,"commercial_render_pixel_count":1000}}');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at)
SELECT submission_id,'00000000-0000-4000-8000-000000209001','00000000-0000-4000-8000-000000209011','colored_print','registered','draft','a4',1,now() FROM v6_cases;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'registered',kind||'.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/209/'||kind||'.pdf',1,'valid' FROM v6_cases;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at)
SELECT analysis_id,file_id,'colored_print','processing','afa-v6-test','{}',now() FROM v6_cases;

GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb),public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
SELECT throws_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v6"}',
 jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(c.payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',20,'analysis_payload',jsonb_set(c.payload,'{evidence,commercial_non_white_pixel_count}','199'::jsonb)))::text),
 '22023',NULL,'V6 completion rejects false printed-pixel evidence') FROM v6_cases c WHERE kind='registered_color';
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v6"}',
 jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(c.payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',20,'analysis_payload',c.payload))::text),
 kind||': V6 completion accepts counted rendered evidence') FROM v6_cases c;
SELECT is((SELECT count(*) FROM public.file_page_analyses p JOIN v6_cases c ON c.analysis_id=p.file_analysis_id WHERE p.colored_pricing_coverage_pct=20),2::bigint,'commercial coverage persists for both color and monochrome');

GRANT SELECT ON v6_cases TO authenticated,service_role;
GRANT INSERT,UPDATE ON v6_cases TO service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000209011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.calculate_registered_customer_colored_print_cost(%L::uuid)',submission_id),kind||': customer costing accepts V6') FROM v6_cases;
SELECT is(public.get_registered_customer_colored_print_cost_preview(submission_id)->'calculation_snapshot'->>'version','6',kind||': versioned snapshot') FROM v6_cases;
SELECT is(public.get_registered_customer_colored_print_cost_preview(submission_id)->'calculation_snapshot'->>'algorithm_version','colored-printable-color-v6',kind||': V6 provenance') FROM v6_cases;
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{evidence,commercial_non_white_pixel_count}','199'::jsonb)
WHERE file_analysis_id=(SELECT analysis_id FROM v6_cases WHERE kind='registered_mono');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_colored_print_cost((SELECT submission_id FROM v6_cases WHERE kind='registered_mono'))$$,'55000',NULL,'V6 costing rejects post-completion count tampering');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=c.payload FROM v6_cases c WHERE p.file_analysis_id=c.analysis_id AND c.kind='registered_mono';
UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{version}','5'::jsonb)
WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_mono');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_colored_print_cost_preview((SELECT submission_id FROM v6_cases WHERE kind='registered_mono'))$$,'P0002',NULL,'V6 preview rejects an inconsistent snapshot version');
RESET ROLE;
UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{version}','6'::jsonb)
WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_mono');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.proceed_registered_customer_colored_print_submission(%L::uuid)',submission_id),'locked V6 preview is readable') FROM v6_cases WHERE kind='registered_color';
SELECT is(public.get_registered_customer_colored_print_cost_preview(submission_id)->>'status','payment_pending','locked V6 preview remains readable') FROM v6_cases WHERE kind='registered_color';
RESET ROLE;
SELECT ok((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_mono'))>0,'V6 monochrome retains a nonzero B&W price');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_mono')),3::numeric,'V6 monochrome uses existing B&W quarter rate');
SELECT is((SELECT calculation_snapshot->'page_analyses'->0->'analysis_payload'->>'pricing_family' FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_mono')),'bw','black-only V6 remains B&W family');
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_colored_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',(SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color'))::text),$$SELECT 1,1,0,0,0,1$$,'V6 snapshot retains unchanged physical classification counts');
SELECT ok((SELECT h.source_pages IS NULL FROM public.order_submissions s CROSS JOIN LATERAL public.swiftpress_colored_snapshot_production_counts(jsonb_set(s.calculation_snapshot,'{version}','5'::jsonb)) h WHERE s.id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color')),'V6 snapshot cannot masquerade as V5');
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',
 jsonb_set(jsonb_set(jsonb_set((SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color')),'{version}','5'::jsonb),'{algorithm_version}','"colored-printable-color-v5"'::jsonb),'{page_analyses,0,analysis_payload,algorithm_version}','"colored-printable-color-v5"'::jsonb)::text),
 $$SELECT 1,1,0,0,0,1$$,'historical V5 snapshot interpretation remains available');
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',
 (jsonb_set(jsonb_set(jsonb_set((SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color')),'{version}','4'::jsonb),'{algorithm_version}','"colored-printable-color-v4"'::jsonb),'{page_analyses,0,analysis_payload,algorithm_version}','"colored-printable-color-v4"'::jsonb)||'{"scanned_pages_per_copy":0}'::jsonb)::text),
 $$SELECT 1,1,0,0,0,1$$,'historical V4 snapshot interpretation remains available');
CREATE TEMP TABLE v6_registered_amount AS SELECT total_amount FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color');
GRANT SELECT ON v6_registered_amount TO service_role;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO v6_cases(kind,session_id,access_token) SELECT 'guest_color',session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000209001');
UPDATE v6_cases SET submission_id=public.create_guest_submission(session_id,access_token,'colored_print') WHERE kind='guest_color';
RESET ROLE;
UPDATE v6_cases SET file_id='00000000-0000-4000-8000-000000209203',analysis_id='00000000-0000-4000-8000-000000209303',tier_code=(SELECT tier_code FROM v6_cases WHERE kind='registered_color'),payload=(SELECT payload FROM v6_cases WHERE kind='registered_color') WHERE kind='guest_color';
UPDATE public.order_submissions SET branch_locked_at=now(),paper_size='a4',quantity=1 WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='guest_color');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'walk_in_temporary','guest_color.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','test/209/guest.pdf',1,'valid' FROM v6_cases WHERE kind='guest_color';
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at)
SELECT analysis_id,file_id,'colored_print','processing','afa-v6-test','{}',now() FROM v6_cases WHERE kind='guest_color';
SELECT lives_ok(format('SELECT public.complete_guest_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v6"}',
 jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',15,'colored_pricing_coverage_pct',20,'analysis_payload',c.payload))::text),'Guest V6 completion accepts same physical page') FROM v6_cases c WHERE kind='guest_color';
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),'Guest V6 cost accepts same page') FROM v6_cases WHERE kind='guest_color';
SELECT is((public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->>'total_amount')::numeric,(SELECT total_amount FROM v6_registered_amount),'Guest and Registered V6 authoritative totals agree') FROM v6_cases WHERE kind='guest_color';
SELECT is(public.get_guest_colored_print_analysis_results(session_id,access_token,submission_id)->'files'->0->'analysis'->'pages'->0->>'colored_pricing_coverage_pct','20.00','Guest V6 result reader exposes authorized commercial coverage') FROM v6_cases WHERE kind='guest_color';
RESET ROLE;

CREATE TEMP TABLE v6_locked_snapshot AS SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM v6_cases WHERE kind='registered_color');
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key)
VALUES ('00000000-0000-4000-8000-000000209401','00000000-0000-4000-8000-000000209101','00000000-0000-4000-8000-000000209001','gcash_online','pending',8,'paymongo','cs_colored209v6','209-v6');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000209401','cs_colored209v6','pay_colored209v6',800,now(),'evt_colored209v6',false)$$,'locked V6 payment finalizes through protected path');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000209101'),1::bigint,'V6 payment creates exactly one order');
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209101'),(SELECT calculation_snapshot FROM v6_locked_snapshot),'V6 payment preserves locked calculation snapshot');

-- A pre-rollout V5 file and a post-rollout V6 file may share an unlocked draft.
CREATE TEMP TABLE v5_page_209 AS SELECT
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","is_blank":false,"commercial_coverage_pct":10,"colored_coverage_pct":2,"colored_pricing_coverage_pct":10,"color_detection_state":"DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb AS payload;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at) VALUES
('00000000-0000-4000-8000-000000209103','00000000-0000-4000-8000-000000209001','00000000-0000-4000-8000-000000209011','colored_print','registered','draft','a4',1,now()),
('00000000-0000-4000-8000-000000209104','00000000-0000-4000-8000-000000209001','00000000-0000-4000-8000-000000209011','colored_print','registered','draft','a4',1,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-4000-8000-000000209204','00000000-0000-4000-8000-000000209103',1,'registered','uniform-v5.pdf','application/pdf','pdf',1024,repeat('c',64),repeat('c',64),'order-files','test/209/uniform-v5.pdf',1,'valid'),
('00000000-0000-4000-8000-000000209205','00000000-0000-4000-8000-000000209104',1,'registered','mixed-v5.pdf','application/pdf','pdf',1024,repeat('d',64),repeat('d',64),'order-files','test/209/mixed-v5.pdf',1,'valid'),
('00000000-0000-4000-8000-000000209206','00000000-0000-4000-8000-000000209104',2,'registered','mixed-v6.pdf','application/pdf','pdf',1024,repeat('e',64),repeat('e',64),'order-files','test/209/mixed-v6.pdf',1,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at) VALUES
('00000000-0000-4000-8000-000000209304','00000000-0000-4000-8000-000000209204','colored_print','completed','afa-v5-test',1,'{"algorithm_version":"colored-printable-color-v5"}',now(),now()),
('00000000-0000-4000-8000-000000209305','00000000-0000-4000-8000-000000209205','colored_print','completed','afa-v5-test',1,'{"algorithm_version":"colored-printable-color-v5"}',now(),now()),
('00000000-0000-4000-8000-000000209306','00000000-0000-4000-8000-000000209206','colored_print','completed','afa-v6-test',1,'{"algorithm_version":"colored-printable-color-v6"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT a.id,1,t.id,t.tier_code,t.display_name,false,2,2,10,p.payload FROM public.file_analyses a CROSS JOIN v5_page_209 p JOIN public.coverage_tiers t ON t.service_code='colored_print' AND t.tier_code='colored_minimum' AND t.is_active WHERE a.id IN ('00000000-0000-4000-8000-000000209304','00000000-0000-4000-8000-000000209305');
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000209306',1,t.id,t.tier_code,t.display_name,false,5,15,20,c.payload FROM v6_cases c JOIN public.coverage_tiers t ON t.service_code='colored_print' AND t.tier_code='colored_quarter' AND t.is_active WHERE c.kind='registered_color';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000209011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000209103')$$,'uniform V5 draft costs with V5 contract');
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000209104')$$,'mixed V5/V6 unlocked draft costs without reanalysis');
RESET ROLE;
SELECT is((SELECT calculation_snapshot->>'version' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209103'),'5','uniform V5 retains version-5 snapshot');
SELECT is((SELECT calculation_snapshot->>'version' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104'),'6','mixed draft uses version-6 snapshot');
SELECT is((SELECT jsonb_agg(p.value->'analysis_payload'->>'algorithm_version' ORDER BY p.ordinality) FROM public.order_submissions s CROSS JOIN LATERAL jsonb_array_elements(s.calculation_snapshot->'page_analyses') WITH ORDINALITY p(value,ordinality) WHERE s.id='00000000-0000-4000-8000-000000209104'),'["colored-printable-color-v5", "colored-printable-color-v6"]'::jsonb,'mixed snapshot preserves per-page V5/V6 provenance');
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',(SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209103')::text),$$SELECT 1,1,0,0,0,1$$,'uniform V5 snapshot validates before locking');
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',(SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104')::text),$$SELECT 2,2,0,0,0,2$$,'mixed V5/V6 snapshot validates before locking');
SELECT ok((SELECT h.source_pages IS NULL FROM public.order_submissions s CROSS JOIN LATERAL public.swiftpress_colored_snapshot_production_counts(jsonb_set(s.calculation_snapshot,'{page_analyses,0,analysis_payload,algorithm_version}','"colored-printable-color-v4"'::jsonb)) h WHERE s.id='00000000-0000-4000-8000-000000209104'),'mixed snapshot rejects an unapproved V4 page');
SELECT ok((SELECT h.source_pages IS NULL FROM public.order_submissions s CROSS JOIN LATERAL public.swiftpress_colored_snapshot_production_counts(jsonb_set(s.calculation_snapshot,'{page_analyses,1,analysis_payload,algorithm_version}','"colored-printable-color-v5"'::jsonb)) h WHERE s.id='00000000-0000-4000-8000-000000209104'),'version-6 snapshot requires at least one V6 page');
CREATE TEMP TABLE locked_v5_209 AS SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209103';
CREATE TEMP TABLE locked_mixed_209 AS SELECT calculation_snapshot,total_amount FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104';
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000209103')$$,'uniform V5 draft locks under V5 contract');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000209104')$$,'mixed V5/V6 draft locks under version-6 contract');
RESET ROLE;
SELECT is((SELECT calculation_snapshot->'page_analyses' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209103'),(SELECT calculation_snapshot->'page_analyses' FROM locked_v5_209),'locking preserves V5 page provenance');
SELECT is((SELECT calculation_snapshot->'page_analyses' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104'),(SELECT calculation_snapshot->'page_analyses' FROM locked_mixed_209),'locking preserves mixed per-page provenance');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104'),(SELECT total_amount FROM locked_mixed_209),'locking preserves mixed authoritative amount');
SELECT results_eq(format('SELECT * FROM public.swiftpress_colored_snapshot_production_counts(%L::jsonb)',(SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104')::text),$$SELECT 2,2,0,0,0,2$$,'mixed snapshot validates after locking');
CREATE TEMP TABLE finalized_mixed_209 AS SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104';
GRANT SELECT ON locked_mixed_209 TO service_role;
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key)
SELECT '00000000-0000-4000-8000-000000209402','00000000-0000-4000-8000-000000209104','00000000-0000-4000-8000-000000209001','gcash_online','pending',total_amount,'paymongo','cs_colored209mixed','209-mixed' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_registered_customer_paymongo_payment(%L::uuid,%L,%L,%s,now(),%L,false)',
 '00000000-0000-4000-8000-000000209402','cs_colored209mixed','pay_colored209mixed',
 (SELECT (total_amount*100)::bigint FROM locked_mixed_209),'evt_colored209mixed'),'mixed locked V5/V6 payment finalizes');
RESET ROLE;
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000209104'),(SELECT calculation_snapshot FROM finalized_mixed_209),'payment leaves mixed locked snapshot immutable');

CREATE TEMP TABLE mixed_guest_209(session_id uuid,access_token text,submission_id uuid);
GRANT SELECT,INSERT,UPDATE ON mixed_guest_209 TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO mixed_guest_209(session_id,access_token) SELECT session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000209001');
UPDATE mixed_guest_209 SET submission_id=public.create_guest_submission(session_id,access_token,'colored_print');
RESET ROLE;
UPDATE public.order_submissions SET branch_locked_at=now(),paper_size='a4',quantity=1 WHERE id=(SELECT submission_id FROM mixed_guest_209);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,(SELECT submission_id FROM mixed_guest_209),seq,'walk_in_temporary',name,'application/pdf','pdf',1024,repeat(hash_char,64),repeat(hash_char,64),'order-files','test/209/guest-mixed-'||seq||'.pdf',1,'valid' FROM (VALUES
 ('00000000-0000-4000-8000-000000209207'::uuid,1,'guest-v5.pdf','f'),
 ('00000000-0000-4000-8000-000000209208'::uuid,2,'guest-v6.pdf','a')) AS f(file_id,seq,name,hash_char);
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES ('00000000-0000-4000-8000-000000209307','00000000-0000-4000-8000-000000209207','colored_print','completed','afa-v5-test',1,'{"algorithm_version":"colored-printable-color-v5"}',now(),now()),
('00000000-0000-4000-8000-000000209308','00000000-0000-4000-8000-000000209208','colored_print','completed','afa-v6-test',1,'{"algorithm_version":"colored-printable-color-v6"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT CASE WHEN p.file_analysis_id='00000000-0000-4000-8000-000000209305' THEN '00000000-0000-4000-8000-000000209307'::uuid ELSE '00000000-0000-4000-8000-000000209308'::uuid END,p.page_number,p.coverage_tier_id,p.tier_code_snapshot,p.tier_name_snapshot,p.has_graphic,p.black_coverage_pct,p.colored_coverage_pct,p.colored_pricing_coverage_pct,p.analysis_payload
FROM public.file_page_analyses p WHERE p.file_analysis_id IN ('00000000-0000-4000-8000-000000209305','00000000-0000-4000-8000-000000209306');
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),'Guest mixed V5/V6 draft costs without reanalysis') FROM mixed_guest_209;
SELECT is((public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->>'total_amount')::numeric,(SELECT total_amount FROM locked_mixed_209),'Guest mixed total equals Registered mixed total') FROM mixed_guest_209;
SELECT is(public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->'calculation_snapshot'->>'version','6','Guest mixed draft uses version-6 snapshot') FROM mixed_guest_209;
SELECT lives_ok(format('SELECT public.proceed_guest_colored_print_submission(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),'Guest mixed draft locks with V5/V6 provenance') FROM mixed_guest_209;
SELECT is(public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->>'status','payment_pending','Guest mixed preview remains readable after locking') FROM mixed_guest_209;
RESET ROLE;
SELECT is((SELECT jsonb_agg(p.value->'analysis_payload'->>'algorithm_version' ORDER BY p.ordinality) FROM public.order_submissions s CROSS JOIN LATERAL jsonb_array_elements(s.calculation_snapshot->'page_analyses') WITH ORDINALITY p(value,ordinality) WHERE s.id=(SELECT submission_id FROM mixed_guest_209)),'["colored-printable-color-v5", "colored-printable-color-v6"]'::jsonb,'Guest locked snapshot preserves both page versions');

-- Both owners retain the exact UTF-8 labels while prices and snapshots stay authoritative.
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000209102' AND description LIKE '%Monochrome — B&W Pricing%'),1::bigint,'registered monochrome description contains the UTF-8 em dash');
SELECT ok(position('C2S Glossy — 120 gsm' IN pg_get_functiondef('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure))>0 AND position('C2S Glossy — 150 gsm' IN pg_get_functiondef('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure))>0 AND position('C2S Matte — 150 gsm' IN pg_get_functiondef('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure))>0,'guest engine preserves three UTF-8 C2S stock names');
SELECT ok(position('C2S Glossy — 120 gsm' IN pg_get_functiondef('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure))>0 AND position('C2S Glossy — 150 gsm' IN pg_get_functiondef('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure))>0 AND position('C2S Matte — 150 gsm' IN pg_get_functiondef('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure))>0,'Registered engine preserves three UTF-8 C2S stock names');
SELECT ok(position('Monochrome — B&W Pricing' IN pg_get_functiondef('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure))>0 AND position('Monochrome — B&W Pricing' IN pg_get_functiondef('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure))>0,'both cost engines preserve UTF-8 monochrome descriptions');
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
REVOKE EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb),public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb) FROM postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_colored_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
CREATE TEMP TABLE v6_protected_owners_209(name text PRIMARY KEY,expected_owner text);
INSERT INTO v6_protected_owners_209 VALUES
('calculate_colored_print_cost_engine','swiftpress_colored_cost_owner'),
('calculate_registered_customer_colored_print_cost_engine','swiftpress_colored_cost_owner'),
('complete_guest_file_analysis','swiftpress_file_analysis_owner'),
('complete_registered_customer_file_analysis','swiftpress_file_analysis_owner'),
('confirm_registered_customer_paymongo_payment','swiftpress_registered_order_owner'),
('enforce_colored_printable_output','swiftpress_registered_order_owner'),
('get_colored_print_configuration_engine','swiftpress_customer_configuration_owner'),
('get_colored_print_cost_preview_engine','swiftpress_colored_cost_owner'),
('get_guest_colored_print_analysis_results','swiftpress_file_analysis_owner'),
('get_registered_customer_colored_print_cost_preview_engine','swiftpress_colored_cost_owner'),
('requeue_registered_customer_stale_colored_analyses','swiftpress_file_analysis_owner'),
('set_colored_print_configuration_engine','swiftpress_customer_configuration_owner'),
('swiftpress_colored_snapshot_production_counts','swiftpress_registered_order_owner');
SELECT is(count(*),13::bigint,'all thirteen protected V6 functions retain their signatures') FROM v6_protected_owners_209 e JOIN pg_proc p ON p.proname=e.name JOIN pg_namespace n ON n.oid=p.pronamespace AND n.nspname='public';
SELECT is(pg_get_userbyid(p.proowner)::text,e.expected_owner,e.name||': protected owner unchanged') FROM v6_protected_owners_209 e JOIN pg_proc p ON p.proname=e.name JOIN pg_namespace n ON n.oid=p.pronamespace AND n.nspname='public';
SELECT ok(p.prosecdef AND NOT EXISTS(SELECT 1 FROM aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE'),e.name||': SECURITY DEFINER and no PUBLIC EXECUTE') FROM v6_protected_owners_209 e JOIN pg_proc p ON p.proname=e.name JOIN pg_namespace n ON n.oid=p.pronamespace AND n.nspname='public';
SELECT ok(NOT has_schema_privilege(role_name,'public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=role_name::regrole AND member='postgres'::regrole AND (inherit_option OR set_option OR grantor='postgres'::regrole)),role_name||': no lasting migration authority') FROM unnest(ARRAY['swiftpress_colored_cost_owner','swiftpress_file_analysis_owner','swiftpress_registered_order_owner','swiftpress_customer_configuration_owner']) role_name;

SELECT * FROM finish();
ROLLBACK;
