BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE correction_cases(n integer,name text,tier text,expected numeric,payload jsonb,submission_id uuid,file_id uuid,analysis_id uuid,preview jsonb);
INSERT INTO correction_cases VALUES (1,'policy-0','bw_minimum',1.5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 0, "commercial_coverage_pct": 0, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208101','00000000-0000-4000-8000-000000208201','00000000-0000-4000-8000-000000208301',NULL);
INSERT INTO correction_cases VALUES (2,'policy-20','bw_minimum',1.5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 20, "commercial_coverage_pct": 20, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208102','00000000-0000-4000-8000-000000208202','00000000-0000-4000-8000-000000208302',NULL);
INSERT INTO correction_cases VALUES (3,'policy-20.01','bw_quarter',3,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 20.01, "commercial_coverage_pct": 20.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208103','00000000-0000-4000-8000-000000208203','00000000-0000-4000-8000-000000208303',NULL);
INSERT INTO correction_cases VALUES (4,'policy-35','bw_quarter',3,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 35, "commercial_coverage_pct": 35, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208104','00000000-0000-4000-8000-000000208204','00000000-0000-4000-8000-000000208304',NULL);
INSERT INTO correction_cases VALUES (5,'policy-35.01','bw_half',4,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 35.01, "commercial_coverage_pct": 35.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208105','00000000-0000-4000-8000-000000208205','00000000-0000-4000-8000-000000208305',NULL);
INSERT INTO correction_cases VALUES (6,'policy-50','bw_half',4,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 50, "commercial_coverage_pct": 50, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208106','00000000-0000-4000-8000-000000208206','00000000-0000-4000-8000-000000208306',NULL);
INSERT INTO correction_cases VALUES (7,'policy-50.01','bw_whole',5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 50.01, "commercial_coverage_pct": 50.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208107','00000000-0000-4000-8000-000000208207','00000000-0000-4000-8000-000000208307',NULL);
INSERT INTO correction_cases VALUES (8,'policy-100','bw_whole',5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 100, "commercial_coverage_pct": 100, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208108','00000000-0000-4000-8000-000000208208','00000000-0000-4000-8000-000000208308',NULL);
INSERT INTO correction_cases VALUES (9,'policy-14.14','bw_minimum',1.5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 14.14, "commercial_coverage_pct": 14.14, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208109','00000000-0000-4000-8000-000000208209','00000000-0000-4000-8000-000000208309',NULL);
INSERT INTO correction_cases VALUES (10,'policy-28.41','bw_quarter',3,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 28.41, "commercial_coverage_pct": 28.41, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208110','00000000-0000-4000-8000-000000208210','00000000-0000-4000-8000-000000208310',NULL);
INSERT INTO correction_cases VALUES (11,'policy-42.68','bw_half',4,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 42.68, "commercial_coverage_pct": 42.68, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208111','00000000-0000-4000-8000-000000208211','00000000-0000-4000-8000-000000208311',NULL);
INSERT INTO correction_cases VALUES (12,'policy-56.92','bw_whole',5,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 56.92, "commercial_coverage_pct": 56.92, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false, "commercial_tier_policy": "bw-v9-commercial-20-35-50-v1"}','00000000-0000-4000-8000-000000208112','00000000-0000-4000-8000-000000208212','00000000-0000-4000-8000-000000208312',NULL);
INSERT INTO correction_cases VALUES (13,'historical-v9','bw_quarter',3,'{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 42.68, "commercial_coverage_pct": 42.68, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false}','00000000-0000-4000-8000-000000208113','00000000-0000-4000-8000-000000208213','00000000-0000-4000-8000-000000208313',NULL);
INSERT INTO public.branches(id,name,address,is_active) VALUES ('00000000-0000-4000-8000-000000208001','MR-01 isolated branch','Test 208',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000208001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000208011','authenticated','authenticated','mr01-owner@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000208012','authenticated','authenticated','mr01-other@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000208011','MR-01 owner','customer',true),
('00000000-0000-4000-8000-000000208012','MR-01 other','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at)
SELECT submission_id,'00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208011','bw_print','registered','draft','a4',1,now() FROM correction_cases;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'registered',name||'.pdf','application/pdf','pdf',1024,repeat('7',64),repeat('7',64),'order-files','test/208/'||name||'.pdf',1,'valid' FROM correction_cases;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
SELECT analysis_id,file_id,'bw_print','completed','afa-mr01-worker-test',1,'{"algorithm_version":"bw-printable-visual-v9"}',now(),now() FROM correction_cases;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT c.analysis_id,1,t.id,t.tier_code,t.display_name,c.payload->>'ordinary_image_present'='true',CASE WHEN c.name='blank' THEN 0 ELSE 7.25 END,0,c.payload
FROM correction_cases c JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=c.tier;
GRANT SELECT ON correction_cases TO authenticated,service_role;
GRANT UPDATE ON correction_cases TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000208011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.calculate_registered_customer_bw_print_cost(%L::uuid)',submission_id),name||': costs under explicit or historical policy') FROM correction_cases;
UPDATE correction_cases SET preview=public.get_registered_customer_bw_print_cost_preview(submission_id);
SELECT is((preview->>'total_amount')::numeric,expected,name||': authoritative base rate') FROM correction_cases;
SELECT is(preview->'page_cost_contract'->>'version','1',name||': additive read capability') FROM correction_cases;
SELECT is(preview->'page_cost_contract'->'pages'->0->>'file_id',file_id::text,name||': owned file mapping') FROM correction_cases;
SELECT ok(preview->'page_cost_contract'->'items'->0->>'file_page_analysis_id'=preview->'page_cost_contract'->'pages'->0->>'file_page_analysis_id',name||': exact component/page relation') FROM correction_cases;
SELECT is(public.get_registered_customer_bw_print_analysis_results(submission_id)->'files'->0->'analysis'->'pages'->0->>'commercial_tier_policy',payload->>'commercial_tier_policy',name||': reader preserves provenance') FROM correction_cases;
RESET ROLE;
SELECT results_eq(format('SELECT * FROM public.swiftpress_bw_snapshot_production_counts(%L::jsonb)',(preview->'calculation_snapshot')::text),$$SELECT 1,1,0,7.25::numeric$$,name||': physical count and black coverage invariant') FROM correction_cases;
SELECT is((SELECT sum(expected) FROM correction_cases WHERE n BETWEEN 9 AND 12),13.5::numeric,'four supplied acceptance coverages total 13.50');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts(jsonb_set((SELECT preview->'calculation_snapshot' FROM correction_cases WHERE n=11),'{page_analyses,0,tier_code}','"bw_quarter"'))),0::bigint,'new policy rejects historical conflicting tier');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT preview->'calculation_snapshot' #- '{page_analyses,0,analysis_payload,commercial_tier_policy}' FROM correction_cases WHERE n=11))),0::bigint,'missing marker never implies new policy');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts(jsonb_set((SELECT preview->'calculation_snapshot' FROM correction_cases WHERE n=13),'{page_analyses,0,analysis_payload,commercial_tier_policy}','"bw-v9-commercial-20-35-50-v1"'))),0::bigint,'historical snapshot cannot claim new policy with old tier');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts(jsonb_set((SELECT preview->'calculation_snapshot' FROM correction_cases WHERE n=11),'{page_analyses,0,analysis_payload,commercial_tier_policy}','null'))),0::bigint,'explicit null marker fails closed');
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{commercial_tier_policy}','"unknown"') WHERE file_analysis_id=(SELECT analysis_id FROM correction_cases WHERE n=11);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM correction_cases WHERE n=11))$$,'55000',NULL,'costing fails closed for unknown policy');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=c.payload FROM correction_cases c WHERE p.file_analysis_id=c.analysis_id AND c.n=11;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission((SELECT submission_id FROM correction_cases WHERE n=11))$$,'new policy proceeds through unchanged payment/output boundary');
SELECT is(public.get_registered_customer_bw_print_cost_preview((SELECT submission_id FROM correction_cases WHERE n=11))->'page_cost_contract'->'pages',(SELECT preview->'page_cost_contract'->'pages' FROM correction_cases WHERE n=11),'payment-pending physical page identity retains the same evidence');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000208012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_bw_print_cost_preview((SELECT submission_id FROM correction_cases WHERE n=1))$$,'P0002',NULL,'preview cannot expose other customer identities');
RESET ROLE;
SELECT ok(NOT has_function_privilege(role,signature,'EXECUTE'),'protected preview remains isolated: '||role||' '||signature)
FROM unnest(ARRAY['anon','authenticated','service_role']) role CROSS JOIN unnest(ARRAY['public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)','public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)','public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)']) signature;
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),41::bigint,'correction preserves 41 application tables');
SELECT ok(NOT has_schema_privilege(role,'public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=role::regrole AND member='postgres'::regrole AND (inherit_option OR set_option OR grantor='postgres'::regrole)),'temporary owner authority fully removed: '||role)
FROM unnest(ARRAY['swiftpress_bw_cost_owner','swiftpress_colored_cost_owner','swiftpress_function_owner','swiftpress_file_analysis_owner','swiftpress_registered_order_owner']) role;

-- Exercise both Colored preview engines through their unchanged authorized wrappers.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at)
VALUES ('00000000-0000-4000-8000-000000208180','00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208011','colored_print','registered','draft','a4',2,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES ('00000000-0000-4000-8000-000000208280','00000000-0000-4000-8000-000000208180',1,'registered','same.pdf','application/pdf','pdf',1024,repeat('c',64),repeat('c',64),'order-files','test/208/colored.pdf',1,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES ('00000000-0000-4000-8000-000000208380','00000000-0000-4000-8000-000000208280','colored_print','completed','afa-test-208',1,'{"algorithm_version":"colored-printable-color-v5"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000208380',1,id,tier_code,display_name,false,2,2,10,
'{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","is_blank":false,"commercial_coverage_pct":10,"colored_pricing_coverage_pct":10,"color_detection_state":"DETECTED","visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'
FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000208011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000208180')$$,'Registered Colored cost/preview works with the existing V5 contract');
SELECT is(public.get_registered_customer_colored_print_cost_preview('00000000-0000-4000-8000-000000208180')->'page_cost_contract'->'pages'->0->>'file_id','00000000-0000-4000-8000-000000208280','Registered Colored exposes only the owned physical file identity');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000208180')$$,'Registered Colored locked preview remains compatible');
SELECT is(public.get_registered_customer_colored_print_cost_preview('00000000-0000-4000-8000-000000208180')->>'status','payment_pending','Registered Colored pending summary stays readable');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000208012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_colored_print_cost_preview('00000000-0000-4000-8000-000000208180')$$,'P0002',NULL,'Registered Colored denies another customer');
RESET ROLE;

INSERT INTO public.branches(id,name,address,is_active) VALUES ('00000000-0000-4000-8000-000000208002','Test 208 other branch','Test only',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000208002';
CREATE TEMP TABLE correction_guest(service text,session_id uuid,access_token text,submission_id uuid,file_id uuid DEFAULT gen_random_uuid(),analysis_id uuid DEFAULT gen_random_uuid(),other_session uuid,other_token text);
GRANT SELECT,INSERT,UPDATE ON correction_guest TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO correction_guest(service,session_id,access_token) SELECT service,g.session_id,g.access_token FROM unnest(ARRAY['bw_print','colored_print']) service CROSS JOIN LATERAL public.create_guest_session('00000000-0000-4000-8000-000000208001') g;
UPDATE correction_guest SET submission_id=public.create_guest_submission(session_id,access_token,service);
UPDATE correction_guest SET (other_session,other_token)=(SELECT session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000208002'));
RESET ROLE;
UPDATE public.order_submissions SET branch_locked_at=now(),paper_size='a4',quantity=2 WHERE id IN (SELECT submission_id FROM correction_guest);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'walk_in_temporary','same.pdf','application/pdf','pdf',1024,repeat('9',64),repeat('9',64),'order-files','test/208/guest-'||service||'.pdf',1,'valid' FROM correction_guest;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
SELECT analysis_id,file_id,service,'completed','afa-test-208',1,jsonb_build_object('algorithm_version',CASE WHEN service='bw_print' THEN 'bw-printable-visual-v9' ELSE 'colored-printable-color-v5' END),now(),now() FROM correction_guest;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT g.analysis_id,1,p.coverage_tier_id,p.tier_code_snapshot,p.tier_name_snapshot,p.has_graphic,p.black_coverage_pct,p.colored_coverage_pct,p.colored_pricing_coverage_pct,p.analysis_payload
FROM correction_guest g JOIN public.file_page_analyses p ON p.file_analysis_id=CASE WHEN g.service='bw_print' THEN '00000000-0000-4000-8000-000000208311'::uuid ELSE '00000000-0000-4000-8000-000000208380'::uuid END;
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.calculate_guest_%s_cost(%L::uuid,%L,%L::uuid)',service,session_id,access_token,submission_id),'Guest '||service||' authorized costing and preview') FROM correction_guest;
SELECT lives_ok(format('SELECT public.proceed_guest_%s_submission(%L::uuid,%L,%L::uuid)',service,session_id,access_token,submission_id),'Guest '||service||' pending preview remains compatible') FROM correction_guest;
SELECT throws_ok(format('SELECT public.get_guest_%s_cost_preview(%L::uuid,%L,%L::uuid)',service,other_session,other_token,submission_id),'P0002',NULL,'Guest '||service||' denies valid other-branch session') FROM correction_guest;
RESET ROLE;
SELECT is(public.get_guest_bw_print_cost_preview(session_id,access_token,submission_id)->'page_cost_contract'->'pages'->0->>'file_id',file_id::text,'Guest B&W maps its owned physical file') FROM correction_guest WHERE service='bw_print';
SELECT is(public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->'page_cost_contract'->'pages'->0->>'file_id',file_id::text,'Guest Colored maps its owned physical file') FROM correction_guest WHERE service='colored_print';
SELECT is((SELECT total_amount FROM public.order_submissions s WHERE s.id=g.submission_id),8::numeric,'Guest new-policy 42.68 page uses Half times two copies') FROM correction_guest g WHERE service='bw_print';
SELECT throws_ok(format('SELECT public.get_%s_cost_preview_engine(%L::uuid,NULL,%L::uuid,%L::uuid)',service,submission_id,session_id,'00000000-0000-4000-8000-000000208002'),'P0002',NULL,service||': engine denies mismatching branch with exact same session') FROM correction_guest;


-- A new marked V9 file and a frozen V8 file share the version-5 mixed snapshot safely.
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT '00000000-0000-4000-8000-000000208290',submission_id,2,'registered','same.pdf','application/pdf','pdf',1024,repeat('8',64),repeat('8',64),'order-files','test/208/legacy-v8.pdf',1,'valid' FROM correction_cases WHERE n=10;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES ('00000000-0000-4000-8000-000000208390','00000000-0000-4000-8000-000000208290','bw_print','completed','afa-historical-v8-test',1,'{"algorithm_version":"bw-printable-visual-v8"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000208390',1,id,tier_code,display_name,false,7.25,0,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":42.68,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'
FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_quarter' AND is_active;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000208011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM correction_cases WHERE n=10))$$,'mixed new-policy V9 and frozen V8 costing preserves both interpretations');
SELECT is((public.get_registered_customer_bw_print_cost_preview((SELECT submission_id FROM correction_cases WHERE n=10))->>'total_amount')::numeric,6::numeric,'mixed snapshot costs new V9 28.41 Quarter plus historical V8 42.68 Quarter');
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission((SELECT submission_id FROM correction_cases WHERE n=10))$$,'mixed marked V9/V8 Proceed retains the protected output guard');
RESET ROLE;
SELECT results_eq(format('SELECT * FROM public.swiftpress_bw_snapshot_production_counts(%L::jsonb)',calculation_snapshot::text),$$SELECT 2,2,0,14.50::numeric$$,'mixed new-policy V9/V8 immutable physical evidence remains valid') FROM public.order_submissions WHERE id=(SELECT submission_id FROM correction_cases WHERE n=10);

-- The exception is one column for two dedicated owners, with unchanged service RLS.
SELECT ok(has_column_privilege(role,'public.submission_cost_items','file_page_analysis_id','SELECT') AND NOT has_table_privilege(role,'public.submission_cost_items','SELECT'),'only column SELECT granted to '||role) FROM unnest(ARRAY['swiftpress_bw_cost_owner','swiftpress_colored_cost_owner']) role;
SELECT ok(NOT has_column_privilege(role,'public.submission_cost_items','file_page_analysis_id','SELECT'),'no page identity SELECT for API role '||role) FROM unnest(ARRAY['anon','authenticated','service_role']) role;
CREATE TEMP TABLE correction_rls(owner_name text,other_rows bigint,own_page_rows bigint);
GRANT INSERT ON correction_rls TO swiftpress_bw_cost_owner,swiftpress_colored_cost_owner;
SET LOCAL ROLE swiftpress_bw_cost_owner;
INSERT INTO correction_rls SELECT current_user,(SELECT count(*) FROM public.submission_cost_items WHERE service_code='colored_print'),(SELECT count(file_page_analysis_id) FROM public.submission_cost_items WHERE service_code='bw_print');
RESET ROLE;
SET LOCAL ROLE swiftpress_colored_cost_owner;
INSERT INTO correction_rls SELECT current_user,(SELECT count(*) FROM public.submission_cost_items WHERE service_code='bw_print'),(SELECT count(file_page_analysis_id) FROM public.submission_cost_items WHERE service_code='colored_print');
RESET ROLE;
SELECT is(other_rows,0::bigint,owner_name||': cannot see the other service page relations') FROM correction_rls;
SELECT ok(own_page_rows>0,owner_name||': can read its own service page relations') FROM correction_rls;

SELECT * FROM finish();
ROLLBACK;
