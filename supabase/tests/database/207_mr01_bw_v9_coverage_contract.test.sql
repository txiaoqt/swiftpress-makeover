BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();
SET LOCAL statement_timeout='60s';
-- Rollback-only test authority for this exact internal helper.
CREATE TEMP TABLE helper_authority_207 AS SELECT p.proacl,m.set_option,m.inherit_option,m.admin_option
 FROM pg_proc p LEFT JOIN pg_auth_members m ON m.roleid=p.proowner
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE p.oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure;

CREATE TEMP TABLE mr01_cases(name text PRIMARY KEY,payload jsonb,expected numeric,submission_id uuid,file_id uuid,analysis_id uuid,snapshot jsonb);

INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('text','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207101','00000000-0000-4000-8000-000000207201','00000000-0000-4000-8000-000000207301');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('vector','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": true, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207202','00000000-0000-4000-8000-000000207302');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image0','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 0, "commercial_coverage_pct": 0, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": true, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207103','00000000-0000-4000-8000-000000207203','00000000-0000-4000-8000-000000207303');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image1','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207104','00000000-0000-4000-8000-000000207204','00000000-0000-4000-8000-000000207304');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image4','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 4, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207105','00000000-0000-4000-8000-000000207205','00000000-0000-4000-8000-000000207305');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image5','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 5, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_and_visual", "base_charge_applicable": true, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,6,'00000000-0000-4000-8000-000000207106','00000000-0000-4000-8000-000000207206','00000000-0000-4000-8000-000000207306');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image_vector0','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": true, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_and_visual", "base_charge_applicable": true, "visual_charge_applicable": true, "eligible_vector_content": true, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,6,'00000000-0000-4000-8000-000000207107','00000000-0000-4000-8000-000000207207','00000000-0000-4000-8000-000000207307');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image_vector4','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 4, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 20, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_and_visual", "base_charge_applicable": true, "visual_charge_applicable": true, "eligible_vector_content": true, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,6,'00000000-0000-4000-8000-000000207108','00000000-0000-4000-8000-000000207208','00000000-0000-4000-8000-000000207308');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('small','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 0, "commercial_coverage_pct": 8, "visual_content_union_pct": 8, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": true, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_fallback_subthreshold_image", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,1.5,'00000000-0000-4000-8000-000000207109','00000000-0000-4000-8000-000000207209','00000000-0000-4000-8000-000000207309');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('small_text','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 30, "commercial_coverage_pct": 30, "visual_content_union_pct": 8, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207110','00000000-0000-4000-8000-000000207210','00000000-0000-4000-8000-000000207310');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('logo','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 0, "commercial_coverage_pct": 1, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": true, "logo_state": "DETECTED", "logo_coverage_pct": 1, "pricing_mode": "base_fallback_logo_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,1.5,'00000000-0000-4000-8000-000000207111','00000000-0000-4000-8000-000000207211','00000000-0000-4000-8000-000000207311');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('image_logo','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 10, "visual_surcharge_tier": "QUARTER_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "DETECTED", "logo_coverage_pct": 1, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": true}'::jsonb,3,'00000000-0000-4000-8000-000000207112','00000000-0000-4000-8000-000000207212','00000000-0000-4000-8000-000000207312');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('blank','{"algorithm_version": "bw-printable-visual-v9", "is_blank": true, "native_text_line_count": 0, "base_content_coverage_pct": 0, "commercial_coverage_pct": 0, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "blank", "base_charge_applicable": false, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,0,'00000000-0000-4000-8000-000000207113','00000000-0000-4000-8000-000000207213','00000000-0000-4000-8000-000000207313');

INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_8.57','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 8.57, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,1.5,'00000000-0000-4000-8000-000000207150','00000000-0000-4000-8000-000000207250','00000000-0000-4000-8000-000000207350');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_8.58','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 8.58, "visual_surcharge_tier": "QUARTER_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,1,'00000000-0000-4000-8000-000000207151','00000000-0000-4000-8000-000000207251','00000000-0000-4000-8000-000000207351');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_13.29','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 13.29, "visual_surcharge_tier": "QUARTER_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,1,'00000000-0000-4000-8000-000000207152','00000000-0000-4000-8000-000000207252','00000000-0000-4000-8000-000000207352');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_13.3','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 13.3, "visual_surcharge_tier": "MEDIUM_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,2,'00000000-0000-4000-8000-000000207153','00000000-0000-4000-8000-000000207253','00000000-0000-4000-8000-000000207353');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_19.95','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 19.95, "visual_surcharge_tier": "MEDIUM_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,2,'00000000-0000-4000-8000-000000207154','00000000-0000-4000-8000-000000207254','00000000-0000-4000-8000-000000207354');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_image_19.96','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 1, "base_content_coverage_pct": 10, "commercial_coverage_pct": 10, "visual_content_union_pct": 19.96, "visual_surcharge_tier": "WHOLE_VISUAL", "visual_content_state": "DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "visual_only", "base_charge_applicable": false, "visual_charge_applicable": true, "eligible_vector_content": false, "ordinary_image_present": true, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207155','00000000-0000-4000-8000-000000207255','00000000-0000-4000-8000-000000207355');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_25','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 25, "commercial_coverage_pct": 25, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,1.5,'00000000-0000-4000-8000-000000207160','00000000-0000-4000-8000-000000207260','00000000-0000-4000-8000-000000207360');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_25.01','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 25.01, "commercial_coverage_pct": 25.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207161','00000000-0000-4000-8000-000000207261','00000000-0000-4000-8000-000000207361');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_50','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 50, "commercial_coverage_pct": 50, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,3,'00000000-0000-4000-8000-000000207162','00000000-0000-4000-8000-000000207262','00000000-0000-4000-8000-000000207362');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_50.01','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 50.01, "commercial_coverage_pct": 50.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,4.50,'00000000-0000-4000-8000-000000207163','00000000-0000-4000-8000-000000207263','00000000-0000-4000-8000-000000207363');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_75','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 75, "commercial_coverage_pct": 75, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,4.50,'00000000-0000-4000-8000-000000207164','00000000-0000-4000-8000-000000207264','00000000-0000-4000-8000-000000207364');
INSERT INTO mr01_cases(name,payload,expected,submission_id,file_id,analysis_id) VALUES ('boundary_vector_75.01','{"algorithm_version": "bw-printable-visual-v9", "is_blank": false, "native_text_line_count": 0, "base_content_coverage_pct": 75.01, "commercial_coverage_pct": 75.01, "visual_content_union_pct": 0, "visual_surcharge_tier": null, "visual_content_state": "NOT_DETECTED", "visual_only": false, "logo_state": "NOT_DETECTED", "logo_coverage_pct": 0, "pricing_mode": "base_only", "base_charge_applicable": true, "visual_charge_applicable": false, "eligible_vector_content": true, "ordinary_image_present": false, "logo_charge_applicable": false}'::jsonb,6.00,'00000000-0000-4000-8000-000000207165','00000000-0000-4000-8000-000000207265','00000000-0000-4000-8000-000000207365');
INSERT INTO public.branches(id,name,address,is_active) VALUES ('00000000-0000-4000-8000-000000207001','MR-01 isolated branch','Test 207',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000207001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000207011','authenticated','authenticated','mr01-owner@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000207012','authenticated','authenticated','mr01-other@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000207011','MR-01 owner','customer',true),
('00000000-0000-4000-8000-000000207012','MR-01 other','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at)
SELECT submission_id,'00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207011','bw_print','registered','draft','a4',1,now() FROM mr01_cases;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'registered',name||'.pdf','application/pdf','pdf',1024,repeat('7',64),repeat('7',64),'order-files','test/207/'||name||'.pdf',1,'valid' FROM mr01_cases;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
SELECT analysis_id,file_id,'bw_print','completed','afa-mr01-worker-test',1,'{"algorithm_version":"bw-printable-visual-v9"}',now(),now() FROM mr01_cases;
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT c.analysis_id,1,t.id,t.tier_code,t.display_name,c.payload->>'ordinary_image_present'='true',CASE WHEN c.name='blank' THEN 0 ELSE 7.25 END,0,c.payload
FROM mr01_cases c JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=CASE WHEN c.name='blank' THEN 'bw_blank' WHEN (c.payload->>'commercial_coverage_pct')::numeric<=25 THEN 'bw_minimum' WHEN (c.payload->>'commercial_coverage_pct')::numeric<=50 THEN 'bw_quarter' WHEN (c.payload->>'commercial_coverage_pct')::numeric<=75 THEN 'bw_half' ELSE 'bw_whole' END;
GRANT SELECT ON mr01_cases TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='text'))$$,'text: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='vector'))$$,'vector: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image0'))$$,'image0: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image1'))$$,'image1: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image4'))$$,'image4: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image5'))$$,'image5: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image_vector0'))$$,'image_vector0: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image_vector4'))$$,'image_vector4: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='small'))$$,'small: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='small_text'))$$,'small_text: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='logo'))$$,'logo: Registered costing accepts valid V9 evidence');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM pg_temp.mr01_cases WHERE name='image_logo'))$$,'image_logo: Registered costing accepts valid V9 evidence');
SELECT lives_ok(format('SELECT public.calculate_registered_customer_bw_print_cost(%L::uuid)',submission_id),name||': authoritative boundary costing') FROM mr01_cases WHERE name LIKE 'boundary_%';
RESET ROLE;
UPDATE mr01_cases c SET snapshot=s.calculation_snapshot FROM public.order_submissions s WHERE s.id=c.submission_id AND c.name<>'blank';
SELECT is(s.total_amount,c.expected,c.name||': component amounts match configured active rates') FROM mr01_cases c JOIN public.order_submissions s ON s.id=c.submission_id WHERE c.name<>'blank';
SELECT is((SELECT count(*) FROM public.submission_cost_items i WHERE i.submission_id=c.submission_id AND i.metadata->>'component'='base'),CASE WHEN c.payload->>'base_charge_applicable'='true' THEN 1 ELSE 0 END::bigint,c.name||': exact Base applicability') FROM mr01_cases c WHERE c.name<>'blank';
SELECT is((SELECT count(*) FROM public.submission_cost_items i WHERE i.submission_id=c.submission_id AND i.metadata->>'component'='visual_content'),CASE WHEN c.payload->>'visual_charge_applicable'='true' THEN 1 ELSE 0 END::bigint,c.name||': exact Visual applicability') FROM mr01_cases c WHERE c.name<>'blank';
SELECT is((SELECT count(*) FROM public.submission_cost_items i WHERE i.submission_id=c.submission_id AND i.metadata->>'component'='logo'),CASE WHEN c.payload->>'logo_charge_applicable'='true' THEN 1 ELSE 0 END::bigint,c.name||': preserved legacy logo applicability') FROM mr01_cases c WHERE c.name<>'blank';
SELECT ok(snapshot->>'version'='5' AND snapshot->>'algorithm_version'='bw-printable-visual-v9' AND snapshot->'files'->0->>'algorithm_version'='bw-printable-visual-v9' AND jsonb_array_length(snapshot->'cost_items')>0,name||': immutable successor versions and rate evidence') FROM mr01_cases WHERE name<>'blank';
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
SELECT results_eq(format('SELECT source_pages,printable_pages,blank_pages,physical_black_coverage_pct FROM public.swiftpress_bw_snapshot_production_counts(%L::jsonb)',snapshot::text),$$SELECT 1,1,0,7.25::numeric$$,name||': physical coverage is independent of pricing mode') FROM mr01_cases WHERE name<>'blank';
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_207;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_207) FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'exact helper ACL restored');

SELECT is(i.description,format('%s.pdf - Page 1 - %s - Visual Coverage Pricing',c.name,CASE c.payload->>'visual_surcharge_tier' WHEN 'QUARTER_VISUAL' THEN 'Quarter visual' WHEN 'MEDIUM_VISUAL' THEN 'Medium visual' ELSE 'Whole visual' END),c.name||': standalone Visual description uses actual tier')
FROM mr01_cases c JOIN public.submission_cost_items i ON i.submission_id=c.submission_id AND i.metadata->>'component'='visual_content' WHERE c.payload->>'pricing_mode'='visual_only';
SELECT is(i.description,format('%s.pdf - Page 1 - Whole visual surcharge',c.name),c.name||': Base plus Visual preserves surcharge description')
FROM mr01_cases c JOIN public.submission_cost_items i ON i.submission_id=c.submission_id AND i.metadata->>'component'='visual_content' WHERE c.payload->>'pricing_mode'='base_and_visual';

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{version}','99'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects unknown version');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{algorithm_version}','"bw-printable-visual-v8"'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects false pure V8 marker');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{total_pages_per_copy}','2'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects source count mismatch');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,black_coverage_pct}','101'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects black out of range');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,black_coverage_pct}','null'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects missing black evidence');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,algorithm_version}','"bw-printable-visual-v8"'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects page/file version mismatch');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,pricing_mode}','"base_only"'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects contradictory image mode');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,native_text_line_count}','-1'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects negative line count');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,native_text_line_count}','1.5'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects fractional line count');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,visual_surcharge_tier}','"QUARTER_VISUAL"'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects contradictory visual tier');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,page_number}','2'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects noncanonical page number');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{files,0,algorithm_version}','"unknown"'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects unknown file algorithm');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,is_blank}','true'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects contradictory blank');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{page_analyses,0,analysis_payload,base_charge_applicable}','true'::jsonb) FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects false Base applicability');
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_207;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_207) FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'exact helper ACL restored');

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT snapshot #- '{page_analyses,0,analysis_payload,native_text_line_count}' FROM mr01_cases WHERE name='image0'))),0::bigint,'helper rejects absent V9 evidence');
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_207;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_207) FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'exact helper ACL restored');
SELECT ok((SELECT proowner='swiftpress_registered_order_owner'::regrole AND provolatile='i' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND proargnames=ARRAY['p_snapshot','source_pages','printable_pages','blank_pages','physical_black_coverage_pct'] FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'helper preserves owner, immutable security attributes and signature');
SELECT ok(NOT has_function_privilege(r,'public.swiftpress_bw_snapshot_production_counts(jsonb)','EXECUTE'),'helper remains inaccessible to '||r) FROM unnest(ARRAY['anon','authenticated','service_role']) r;
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure AND a.grantee=0),'helper has no PUBLIC execution');
SELECT ok(NOT has_schema_privilege(r,'public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=r::regrole AND member='postgres'::regrole AND (inherit_option OR set_option OR grantor='postgres'::regrole)),'temporary authority cleaned up for '||r) FROM unnest(ARRAY['swiftpress_bw_cost_owner','swiftpress_registered_order_owner','swiftpress_file_analysis_owner','swiftpress_function_owner']) r;
SELECT ok(pg_get_functiondef('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) LIKE '%PT409%' AND pg_get_functiondef('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) NOT LIKE '%40001%','Proceed retains PT409 retry safety');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NULL
 AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 WHEN EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relnamespace='public'::regnamespace AND relkind='r')
 AND EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relnamespace='public'::regnamespace AND relkind='r') THEN 43
 ELSE -1 END)::bigint,'MR-01 creates no application tables');



UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{native_text_line_count}','5') WHERE file_analysis_id=(SELECT analysis_id FROM mr01_cases WHERE name='image4');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM mr01_cases WHERE name='image4'))$$,'55000',NULL,'cost engine rejects 5-line evidence falsely requesting Visual-only');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=c.payload FROM mr01_cases c WHERE p.file_analysis_id=c.analysis_id AND c.name='image4';
UPDATE public.file_page_analyses SET analysis_payload=analysis_payload-'base_charge_applicable' WHERE file_analysis_id=(SELECT analysis_id FROM mr01_cases WHERE name='image4');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM mr01_cases WHERE name='image4'))$$,'55000',NULL,'cost engine rejects missing applicability evidence');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=c.payload FROM mr01_cases c WHERE p.file_analysis_id=c.analysis_id AND c.name='image4';

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT '00000000-0000-4000-8000-000000207299',submission_id,2,'registered','historical-v8.pdf','application/pdf','pdf',1024,repeat('8',64),repeat('8',64),'order-files','test/207/v8.pdf',1,'valid' FROM mr01_cases WHERE name='image0';
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000207399','00000000-0000-4000-8000-000000207299','bw_print','completed','afa-old-worker-test',1,'{"algorithm_version":"bw-printable-visual-v8"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000207399',1,id,tier_code,display_name,false,11,0,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}' FROM public.coverage_tiers WHERE tier_code='bw_minimum' AND service_code='bw_print';
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM mr01_cases WHERE name='image0'))$$,'mutable mixed V8/V9 draft costs without overwriting completed analyses');
SELECT lives_ok($$SELECT public.get_registered_customer_bw_print_analysis_results((SELECT submission_id FROM mr01_cases WHERE name='image0'))$$,'Registered read contract accepts both file versions');
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission((SELECT submission_id FROM mr01_cases WHERE name='image0'))$$,'mixed draft Proceed works through the unchanged printable-output guard');
RESET ROLE;
UPDATE mr01_cases c SET snapshot=s.calculation_snapshot FROM public.order_submissions s WHERE s.id=c.submission_id AND c.name='image0';
SELECT is((SELECT snapshot->>'algorithm_version' FROM mr01_cases WHERE name='image0'),'bw-printable-visual-mixed-v8-v9','mixed snapshot is truthfully identified');
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
SELECT results_eq((SELECT format('SELECT source_pages,printable_pages,blank_pages,physical_black_coverage_pct FROM public.swiftpress_bw_snapshot_production_counts(%L::jsonb)',snapshot) FROM mr01_cases WHERE name='image0'),$$SELECT 2,2,0,18.25::numeric$$,'mixed helper adds actual persisted physical measurements');
SELECT is((SELECT count(*) FROM public.swiftpress_bw_snapshot_production_counts((SELECT jsonb_set(snapshot,'{algorithm_version}','"bw-printable-visual-v9"') FROM mr01_cases WHERE name='image0'))),0::bigint,'mixed cannot masquerade as pure V9');
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_207;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_207) FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'exact helper ACL restored');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT submission_id FROM mr01_cases WHERE name='image0')),4.50::numeric,'mixed prices V8 Base and V9 standalone Visual independently');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM mr01_cases WHERE name='image0'))$$,'P0002',NULL,'locked snapshots cannot be recalculated');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_bw_print_analysis_results((SELECT submission_id FROM mr01_cases WHERE name='text'))$$,'P0002',NULL,'Registered result reader denies other customer');
RESET ROLE;

CREATE TEMP TABLE mr01_guest(session_id uuid,access_token text,submission_id uuid,other_session uuid,other_token text);
GRANT SELECT,INSERT,UPDATE ON mr01_guest TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO mr01_guest(session_id,access_token) SELECT session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000207001');
UPDATE mr01_guest SET submission_id=public.create_guest_submission(session_id,access_token,'bw_print');
UPDATE mr01_guest SET (other_session,other_token)=(SELECT session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000207001'));
RESET ROLE;
UPDATE public.order_submissions SET branch_locked_at=now(),paper_size='a4',quantity=1 WHERE id=(SELECT submission_id FROM mr01_guest);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT '00000000-0000-4000-8000-000000207298',submission_id,1,'walk_in_temporary','guest-v9.pdf','application/pdf','pdf',1024,repeat('9',64),repeat('9',64),'order-files','test/207/guest-v9.pdf',1,'valid' FROM mr01_guest;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at) VALUES ('00000000-0000-4000-8000-000000207398','00000000-0000-4000-8000-000000207298','bw_print','completed','afa-mr01-worker-test',1,'{"algorithm_version":"bw-printable-visual-v9"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000207398',1,p.coverage_tier_id,p.tier_code_snapshot,p.tier_name_snapshot,p.has_graphic,p.black_coverage_pct,0,p.analysis_payload FROM public.file_page_analyses p JOIN mr01_cases c ON c.analysis_id=p.file_analysis_id WHERE c.name='image4';
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.get_guest_bw_print_analysis_results(session_id,access_token,submission_id) FROM mr01_guest$$,'Guest result reader accepts V9 without changing generic overview');
SELECT lives_ok($$SELECT public.calculate_guest_bw_print_cost(session_id,access_token,submission_id) FROM mr01_guest$$,'Guest costing accepts V9 through the existing session wrapper');
SELECT throws_ok($$SELECT public.get_guest_bw_print_analysis_results(other_session,other_token,submission_id) FROM mr01_guest$$,'P0002',NULL,'Guest reader denies another valid same-branch session');
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT submission_id FROM mr01_guest)),(SELECT expected FROM mr01_cases WHERE name='image4'),'Registered and Guest V9 amounts are identical');
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_bw_print_analysis_results(session_id,'invalid-token',submission_id) FROM mr01_guest$$,'28000',NULL,'Guest reader rejects invalid credentials');
SELECT lives_ok($$SELECT public.proceed_guest_bw_print_submission(session_id,access_token,submission_id) FROM mr01_guest$$,'Guest V9 Proceed retains locking and unchanged output guard');
RESET ROLE;
SELECT ok((SELECT configuration_locked_at IS NOT NULL AND calculation_snapshot->>'printable_pages_per_copy'='1' FROM public.order_submissions WHERE id=(SELECT submission_id FROM mr01_guest)),'Guest V9 locks the trusted physical counts');

-- The blank-only successor helper reports zero printable production, independently of price.
UPDATE mr01_cases c SET snapshot=jsonb_build_object('version',5,'service_code','bw_print','algorithm_version','bw-printable-visual-v9','algorithm_versions',jsonb_build_array('bw-printable-visual-v9'),'total_pages_per_copy',1,'copies',1,'files',jsonb_build_array(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'page_count',1,'algorithm_version','bw-printable-visual-v9')),'page_analyses',jsonb_build_array(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'page_number',1,'tier_code','bw_blank','black_coverage_pct',0,'analysis_payload',c.payload)),'finishing_items','[]'::jsonb,'cost_items','[]'::jsonb) WHERE name='blank';
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) TO postgres;
RESET ROLE;
SELECT results_eq((SELECT format('SELECT source_pages,printable_pages,blank_pages,physical_black_coverage_pct FROM public.swiftpress_bw_snapshot_production_counts(%L::jsonb)',snapshot) FROM mr01_cases WHERE name='blank'),$$SELECT 1,0,1,0::numeric$$,'blank-only V9 is nonprintable and consumes no physical black coverage');
SELECT results_eq($$SELECT * FROM public.swiftpress_bw_snapshot_production_counts('{"version":4,"service_code":"bw_print","algorithm_version":"bw-printable-visual-v8","copies":1,"total_pages_per_copy":2,"files":[{}],"finishing_items":[],"page_analyses":[{"file_id":"legacy","page_number":1,"tier_code":"bw_minimum","black_coverage_pct":12.34,"analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false}},{"file_id":"legacy","page_number":2,"tier_code":"bw_blank","black_coverage_pct":0,"analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":true}}]}'::jsonb)$$,$$SELECT 2,1,1,12.34::numeric$$,'historical V8 retains original acceptance without new V9 structural requirements');
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_207;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_207) FROM pg_proc WHERE oid='public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure),'exact helper ACL restored');


-- Final-production guards: exact definitions replayed from pinned d8d63530.
-- MR08/claim compatibility intentionally supersedes the original MR01-stage hashes.
SELECT is(md5(pg_get_functiondef(signature::regprocedure)),expected,'protected production downstream caller: '||signature)
FROM (VALUES
('public.enforce_bw_printable_output()','a59ab83c4590cf574f63fdc7511c81a4'),
('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','61059566b138627a348c67b4d6509442'),
('public.swiftpress_order_duration_seconds(uuid)','1444bc366d70b8cdde131bafe9ae2959'),
('public.get_branch_bw_print_queue()','c1ef5a2ebd92f00e6d9f54acf7f8f755'),
('public.release_bw_print_order(uuid,text,public.verification_method)','8662d988a38d5fccac2bebbb31345dbe')
) protected(signature,expected);
SELECT ok(p.proowner=expected::regrole AND p.prosecdef AND p.proconfig @> ARRAY['search_path=pg_catalog'],'retained security metadata for '||signature)
FROM (VALUES
('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)','swiftpress_bw_cost_owner'),
('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)','swiftpress_bw_cost_owner'),
('public.get_registered_customer_bw_print_analysis_results(uuid)','swiftpress_function_owner'),
('public.get_guest_bw_print_analysis_results(uuid,text,uuid)','swiftpress_file_analysis_owner')
) protected(signature,expected) JOIN pg_proc p ON p.oid=signature::regprocedure;
SELECT ok(NOT has_function_privilege(r,signature,'EXECUTE'),'no direct '||r||' execution of '||signature)
FROM unnest(ARRAY['anon','authenticated','service_role']) r
CROSS JOIN unnest(ARRAY['public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)','public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)']) signature;


SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_bw_print_configuration(submission_id,'a4',2,'lamination',NULL,jsonb_build_array(jsonb_build_object('file_id',file_id,'page_number',1,'quantity',2))) FROM mr01_cases WHERE name='image1'$$,'V9 configuration retains copies and printable-page finishing authority');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost(submission_id) FROM mr01_cases WHERE name='image1'$$,'V9 copied Visual-only page with finishing calculates');
RESET ROLE;
SELECT is((SELECT s.total_amount FROM public.order_submissions s JOIN mr01_cases c ON c.submission_id=s.id WHERE c.name='image1'),(SELECT expected*2+(SELECT amount*2 FROM public.finishing_rates WHERE finishing_code='lamination' AND is_active) FROM mr01_cases WHERE name='image1'),'copies, page subtotal, finishing and final total reconcile with unchanged rates');
SELECT ok((SELECT s.calculation_snapshot->>'copies'='2' AND (s.calculation_snapshot->>'subtotal_amount')::numeric=6 AND (s.calculation_snapshot->>'total_amount')::numeric=s.total_amount FROM public.order_submissions s JOIN mr01_cases c ON c.submission_id=s.id WHERE c.name='image1'),'successor snapshot records accurate copies and accounting amounts');

-- Isolated mutable V8 fixture checks historical description without altering locked evidence.
UPDATE public.file_analyses SET summary='{"algorithm_version":"bw-printable-visual-v8"}' WHERE id=(SELECT analysis_id FROM mr01_cases WHERE name='image4');
UPDATE public.file_page_analyses SET analysis_payload='{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"DETECTED","visual_content_union_pct":10,"visual_surcharge_tier":"QUARTER_VISUAL","visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}' WHERE file_analysis_id=(SELECT analysis_id FROM mr01_cases WHERE name='image4');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost((SELECT submission_id FROM mr01_cases WHERE name='image4'))$$,'historical V8 Visual description fixture costs successfully');
RESET ROLE;
SELECT is((SELECT description FROM public.submission_cost_items WHERE submission_id=(SELECT submission_id FROM mr01_cases WHERE name='image4') AND metadata->>'component'='visual_content'),'image4.pdf - Page 1 - Quarter visual surcharge','historical V8 retains surcharge description');

SELECT * FROM finish();
ROLLBACK;
