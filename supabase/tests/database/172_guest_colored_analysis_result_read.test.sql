BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT extensions.plan(13);

INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000172001','Guest Colored 172','QA',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000172001';
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
VALUES('00000000-0000-4000-8000-000000172002','00000000-0000-4000-8000-000000172001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,expires_at,status,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000172003','00000000-0000-4000-8000-000000172001','00000000-0000-4000-8000-000000172002','colored_print','walk_in',clock_timestamp()+interval '30 minutes','draft',clock_timestamp());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000172004','00000000-0000-4000-8000-000000172003',1,'walk_in_temporary','Colored-25-172.pdf','application/pdf','pdf',25000,repeat('b',64),repeat('b',64),'order-files','walk-in/172/1',25,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000172005','00000000-0000-4000-8000-000000172004','colored_print','completed','swiftpress-afa-v1',25,'{"algorithm_version":"colored-printable-color-v5"}',clock_timestamp()-interval '10 seconds',clock_timestamp());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000172005',page_number,tier.id,tier.tier_code,tier.display_name,false,2,10,10,
  jsonb_build_object('algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR','pricing_family','colored','is_blank',false,'commercial_coverage_pct',10,'colored_pricing_coverage_pct',10,'color_detection_state','DETECTED','visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_coverage_pct',0,'logo_state','NOT_DETECTED')
FROM generate_series(1,25) page_number
CROSS JOIN LATERAL (SELECT id,tier_code,display_name FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active LIMIT 1) tier;

SELECT extensions.ok(
  has_function_privilege('service_role','public.get_guest_colored_print_analysis_results(uuid,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.get_guest_colored_print_analysis_results(uuid,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.get_guest_colored_print_analysis_results(uuid,text,uuid)','EXECUTE'),
  'Guest Colored detail wrapper retains service-role-only execution'
);

SET LOCAL statement_timeout='5s';
SET LOCAL ROLE service_role;
SELECT extensions.lives_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'25-page valid V5 result completes within the bounded local timeout');
SELECT pg_catalog.set_config('swiftpress.test172.result',public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')::text,true);
RESET ROLE;

SELECT extensions.is((current_setting('swiftpress.test172.result')::jsonb->>'submission_id')::uuid,'00000000-0000-4000-8000-000000172003'::uuid,'result preserves submission identity');
SELECT extensions.is(current_setting('swiftpress.test172.result')::jsonb->>'service_code','colored_print','result preserves Colored service identity');
SELECT extensions.is(jsonb_array_length(current_setting('swiftpress.test172.result')::jsonb#>'{files,0,analysis,pages}'),25,'result returns all 25 pages');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(current_setting('swiftpress.test172.result')::jsonb#>'{files,0,analysis,pages}') WITH ORDINALITY p(value,position) WHERE (value->>'page_number')::integer<>position),'result pages remain ordered 1 through 25');
SELECT extensions.ok(
  (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test172.result')::jsonb) key)=ARRAY['files','service_code','submission_id']
  AND (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test172.result')::jsonb#>'{files,0}') key)=ARRAY['analysis','file_id','file_sequence','original_file_name','validation_status']
  AND (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test172.result')::jsonb#>'{files,0,analysis}') key)=ARRAY['pages','status','total_pages']
  AND (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test172.result')::jsonb#>'{files,0,analysis,pages,0}') key)=ARRAY['black_coverage_pct','colored_pricing_coverage_pct','commercial_coverage_pct','has_graphic','is_blank','page_classification','page_number','pricing_family','tier_code_snapshot','tier_name_snapshot'],
  'result retains the exact customer-safe object shapes'
);

UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"wrong"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','wrong page algorithm fails closed');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"colored-printable-color-v5"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;

UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{page_classification}','"INVALID"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','invalid classification fails closed');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{page_classification}','"ACTUAL_COLOR"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;

UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{is_blank}','"false"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','invalid JSON boolean type fails closed');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{is_blank}','false') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;

UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{colored_pricing_coverage_pct}','11') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','pricing coverage mismatch fails closed');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{colored_pricing_coverage_pct}','10') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;

UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{pricing_family}','"bw"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','pricing family mismatch fails closed');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{pricing_family}','"colored"') WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;

DELETE FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000172005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_analysis_results('00000000-0000-4000-8000-000000172002',repeat('a',64),'00000000-0000-4000-8000-000000172003')$$,'55000','SwiftPress Guest Colored analysis results are inconsistent','missing first page and invalid range fail closed');
RESET ROLE;

SELECT * FROM extensions.finish();
ROLLBACK;
