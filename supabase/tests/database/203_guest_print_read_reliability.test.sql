BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT extensions.plan(57);

-- Fixtures follow Test 172 and B&W V8 Tests 068/074; older pricing tests remain unchanged.
INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000203001','Guest Colored 203','QA',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000203001';
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
VALUES('00000000-0000-4000-8000-000000203002','00000000-0000-4000-8000-000000203001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,expires_at,status,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000203003','00000000-0000-4000-8000-000000203001','00000000-0000-4000-8000-000000203002','colored_print','walk_in',clock_timestamp()+interval '30 minutes','draft',clock_timestamp());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000203004','00000000-0000-4000-8000-000000203003',1,'walk_in_temporary','Colored-25-203.pdf','application/pdf','pdf',25000,repeat('b',64),repeat('b',64),'order-files','walk-in/203/1',25,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000203005','00000000-0000-4000-8000-000000203004','colored_print','completed','swiftpress-afa-v1',25,'{"algorithm_version":"colored-printable-color-v5"}',clock_timestamp()-interval '10 seconds',clock_timestamp());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000203005',page_number,tier.id,tier.tier_code,tier.display_name,false,2,10,10,
  jsonb_build_object('algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR','pricing_family','colored','is_blank',false,'commercial_coverage_pct',10,'colored_pricing_coverage_pct',10,'color_detection_state','DETECTED','visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_coverage_pct',0,'logo_state','NOT_DETECTED')
FROM generate_series(1,25) page_number
CROSS JOIN LATERAL (SELECT id,tier_code,display_name FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active LIMIT 1) tier;

INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,expires_at,status,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000203013','00000000-0000-4000-8000-000000203001','00000000-0000-4000-8000-000000203002','bw_print','walk_in',clock_timestamp()+interval '30 minutes','draft',clock_timestamp());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000203014','00000000-0000-4000-8000-000000203013',1,'walk_in_temporary','Colored-25-203.pdf','application/pdf','pdf',25000,repeat('b',64),repeat('b',64),'order-files','walk-in/203/bw1',25,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000203015','00000000-0000-4000-8000-000000203014','bw_print','completed','swiftpress-afa-v1',25,'{"algorithm_version":"bw-printable-visual-v8"}',clock_timestamp()-interval '10 seconds',clock_timestamp());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000203015',n,t.id,t.tier_code,t.display_name,false,CASE WHEN n=25 THEN 0 ELSE 2 END,0,
jsonb_build_object('algorithm_version','bw-printable-visual-v8','is_blank',n=25,'commercial_coverage_pct',CASE WHEN n=25 THEN 0 ELSE 10 END,'visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_only',false,'logo_state','NOT_DETECTED')
FROM generate_series(1,25) n JOIN public.coverage_tiers t ON t.service_code='bw_print' AND t.tier_code=CASE WHEN n=25 THEN 'bw_blank' ELSE 'bw_minimum' END;

-- A second active B&W file detects accidental multiplication and cross-analysis aggregation.
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000203016','00000000-0000-4000-8000-000000203013',2,'walk_in_temporary','second203.pdf','application/pdf','pdf',1000,repeat('c',64),repeat('c',64),'order-files','walk-in/203/2',1,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000203017','00000000-0000-4000-8000-000000203016','bw_print','completed','swiftpress-afa-v1',1,'{"algorithm_version":"bw-printable-visual-v8"}',clock_timestamp(),clock_timestamp());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-4000-8000-000000203017',1,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;

-- Metadata/security
SELECT extensions.is((SELECT pg_get_userbyid(proowner)::text FROM pg_proc WHERE oid='public.get_guest_bw_print_analysis_results(uuid,text,uuid)'::regprocedure),'swiftpress_file_analysis_owner','get_guest_bw_print_analysis_results(uuid,text,uuid) owner preserved');
SELECT extensions.ok((SELECT prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_guest_bw_print_analysis_results(uuid,text,uuid)'::regprocedure),'get_guest_bw_print_analysis_results(uuid,text,uuid) STABLE definer fixed search path');
SELECT extensions.ok(NOT has_function_privilege('anon','public.get_guest_bw_print_analysis_results(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_guest_bw_print_analysis_results(uuid,text,uuid)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl WHERE p.oid='public.get_guest_bw_print_analysis_results(uuid,text,uuid)'::regprocedure AND acl.grantee=0),'get_guest_bw_print_analysis_results(uuid,text,uuid) no browser or PUBLIC execution');
SELECT extensions.ok(has_function_privilege('service_role','public.get_guest_bw_print_analysis_results(uuid,text,uuid)','EXECUTE'),'detail service-role execution preserved');
SELECT extensions.is((SELECT pg_get_userbyid(proowner)::text FROM pg_proc WHERE oid='public.get_bw_print_configuration_engine(uuid,uuid,uuid)'::regprocedure),'swiftpress_customer_configuration_owner','get_bw_print_configuration_engine(uuid,uuid,uuid) owner preserved');
SELECT extensions.ok((SELECT prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_bw_print_configuration_engine(uuid,uuid,uuid)'::regprocedure),'get_bw_print_configuration_engine(uuid,uuid,uuid) STABLE definer fixed search path');
SELECT extensions.ok(NOT has_function_privilege('anon','public.get_bw_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_bw_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl WHERE p.oid='public.get_bw_print_configuration_engine(uuid,uuid,uuid)'::regprocedure AND acl.grantee=0),'get_bw_print_configuration_engine(uuid,uuid,uuid) no browser or PUBLIC execution');
SELECT extensions.ok(has_function_privilege('swiftpress_function_owner','public.get_bw_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_bw_print_configuration_engine(uuid,uuid,uuid)','EXECUTE'),'get_bw_print_configuration_engine(uuid,uuid,uuid) internal execution preserved');
SELECT extensions.is((SELECT pg_get_userbyid(proowner)::text FROM pg_proc WHERE oid='public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure),'swiftpress_customer_configuration_owner','get_colored_print_configuration_engine(uuid,uuid,uuid) owner preserved');
SELECT extensions.ok((SELECT prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure),'get_colored_print_configuration_engine(uuid,uuid,uuid) STABLE definer fixed search path');
SELECT extensions.ok(NOT has_function_privilege('anon','public.get_colored_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_colored_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl WHERE p.oid='public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure AND acl.grantee=0),'get_colored_print_configuration_engine(uuid,uuid,uuid) no browser or PUBLIC execution');
SELECT extensions.ok(has_function_privilege('swiftpress_function_owner','public.get_colored_print_configuration_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_colored_print_configuration_engine(uuid,uuid,uuid)','EXECUTE'),'get_colored_print_configuration_engine(uuid,uuid,uuid) internal execution preserved');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM (VALUES('anon'),('authenticated')) r(role_name) CROSS JOIN (VALUES('public.file_analyses'),('public.file_page_analyses')) t(table_name) WHERE has_table_privilege(r.role_name,t.table_name,'SELECT,INSERT,UPDATE,DELETE')),'no direct browser analysis authority');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND roleid IN ('swiftpress_file_analysis_owner'::regrole,'swiftpress_customer_configuration_owner'::regrole) AND (inherit_option OR set_option)) AND NOT has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') AND NOT has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE'),'temporary SET authority and schema CREATE revoked');
SET LOCAL statement_timeout='5s';
SET LOCAL ROLE service_role;
SELECT extensions.lives_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'detail completes under five-second local timeout');
SELECT set_config('swiftpress.test203.detail',(public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013'))::text,true);
SELECT extensions.lives_ok($$SELECT public.get_guest_bw_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'bwconfig completes under five-second local timeout');
SELECT set_config('swiftpress.test203.bwconfig',(public.get_guest_bw_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013'))::text,true);
SELECT extensions.lives_ok($$SELECT public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203003')$$,'colorconfig completes under five-second local timeout');
SELECT set_config('swiftpress.test203.colorconfig',(public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203003'))::text,true);
RESET ROLE;
SELECT extensions.is(current_setting('swiftpress.test203.detail')::jsonb->>'submission_id','00000000-0000-4000-8000-000000203013','submission identity preserved');
SELECT extensions.is(current_setting('swiftpress.test203.detail')::jsonb->>'service_code','bw_print','service identity preserved');
SELECT extensions.is(jsonb_array_length(current_setting('swiftpress.test203.detail')::jsonb->'files'),2,'two active files returned exactly once');
SELECT extensions.is(jsonb_array_length(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0,analysis,pages}'),25,'all 25 first-file pages returned');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(current_setting('swiftpress.test203.detail')::jsonb->'files') WITH ORDINALITY f(value,position) WHERE (value->>'file_sequence')::integer<>position) AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0,analysis,pages}') WITH ORDINALITY p(value,position) WHERE (value->>'page_number')::integer<>position),'file and page ordering preserved');
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.detail')::jsonb) key)=ARRAY['files','service_code','submission_id'],'exact customer-safe keys top level');
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0}') key)=ARRAY['analysis','file_id','file_sequence','original_file_name','validation_status'],'exact customer-safe keys {files,0}');
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0,analysis}') key)=ARRAY['pages','status','total_pages'],'exact customer-safe keys {files,0,analysis}');
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0,analysis,pages,0}') key)=ARRAY['black_coverage_pct','commercial_coverage_pct','has_graphic','is_blank','logo_state','page_number','tier_code_snapshot','tier_name_snapshot','visual_content_state','visual_content_union_pct','visual_only'],'exact customer-safe keys {files,0,analysis,pages,0}');
SELECT extensions.is(current_setting('swiftpress.test203.detail')::jsonb#>'{files,0,analysis,pages}',(SELECT jsonb_agg(jsonb_build_object('page_number',page_number,'tier_code_snapshot',tier_code_snapshot,'tier_name_snapshot',tier_name_snapshot,'has_graphic',has_graphic,'black_coverage_pct',black_coverage_pct,'is_blank',analysis_payload->'is_blank','commercial_coverage_pct',analysis_payload->'commercial_coverage_pct','visual_content_union_pct',analysis_payload->'visual_content_union_pct','visual_only',analysis_payload->'visual_only','visual_content_state',analysis_payload->>'visual_content_state','logo_state',analysis_payload->>'logo_state') ORDER BY page_number) FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203015'),'every page value and JSON type preserved including blank page');
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.bwconfig')::jsonb) key)=ARRAY['files','finishing_availability','finishing_items','paper_size','quantity','service_code','submission_id'] AND current_setting('swiftpress.test203.bwconfig')::jsonb->>'service_code'='bw_print' AND jsonb_typeof(current_setting('swiftpress.test203.bwconfig')::jsonb->'files')='array' AND jsonb_typeof(current_setting('swiftpress.test203.bwconfig')::jsonb->'finishing_items')='array','bwconfig parser-compatible configuration shape');
-- Check the internal helper through its existing owner authority.
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
SELECT set_config('swiftpress.test203.expected_finishing',public.swiftpress_finishing_availability('00000000-0000-4000-8000-000000203013')::text,true);
RESET ROLE;
SELECT extensions.is(current_setting('swiftpress.test203.bwconfig')::jsonb->'finishing_availability',current_setting('swiftpress.test203.expected_finishing')::jsonb,'bwconfig finishing availability preserved');
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
SELECT extensions.ok((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(current_setting('swiftpress.test203.colorconfig')::jsonb) key)=ARRAY['files','finishing_availability','finishing_items','paper_size','paper_stock','quantity','service_code','submission_id'] AND current_setting('swiftpress.test203.colorconfig')::jsonb->>'service_code'='colored_print' AND jsonb_typeof(current_setting('swiftpress.test203.colorconfig')::jsonb->'files')='array' AND jsonb_typeof(current_setting('swiftpress.test203.colorconfig')::jsonb->'finishing_items')='array','colorconfig parser-compatible configuration shape');
-- Check the internal helper through its existing owner authority.
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
SELECT set_config('swiftpress.test203.expected_finishing',public.swiftpress_finishing_availability('00000000-0000-4000-8000-000000203003')::text,true);
RESET ROLE;
SELECT extensions.is(current_setting('swiftpress.test203.colorconfig')::jsonb->'finishing_availability',current_setting('swiftpress.test203.expected_finishing')::jsonb,'colorconfig finishing availability preserved');
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
CREATE TEMP TABLE saved_pages AS SELECT * FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203015';
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"wrong"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','wrong page algorithm');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{is_blank}','"false"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','invalid JSON boolean');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{commercial_coverage_pct}','"bad"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','malformed commercial numeric safely rejected');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{visual_content_union_pct}','"bad"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','malformed visual numeric safely rejected');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{visual_only}','"false"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','invalid visual boolean');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{commercial_coverage_pct}','35'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','tier mismatch');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{commercial_coverage_pct}','101'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','commercial range invalid');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{visual_content_union_pct}','101'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','visual range invalid');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{visual_content_state}','"INVALID"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','invalid visual state');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{logo_state}','"INVALID"'::jsonb) WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','invalid logo state');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET coverage_tier_id=NULL WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','missing coverage tier');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET black_coverage_pct=NULL WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','missing black coverage');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{visual_only}','true') WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=25;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','blank-page invariant');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
UPDATE public.file_page_analyses SET page_number=26 WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=25;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','invalid last page range');
RESET ROLE;
UPDATE public.file_page_analyses p SET analysis_payload=s.analysis_payload,coverage_tier_id=s.coverage_tier_id,black_coverage_pct=s.black_coverage_pct,page_number=s.page_number FROM saved_pages s WHERE p.id=s.id;
DELETE FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203015' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','missing first page fails detail closed');
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress B&W analysis is incomplete','B&W page count mismatch');
RESET ROLE;
INSERT INTO public.file_page_analyses OVERRIDING SYSTEM VALUE SELECT * FROM saved_pages WHERE page_number=1;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"wrong"') WHERE file_analysis_id='00000000-0000-4000-8000-000000203005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203003')$$,'55000','SwiftPress Colored analysis is incomplete','Colored page algorithm mismatch');
RESET ROLE;
DELETE FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203005' AND page_number=1;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203003')$$,'55000','SwiftPress Colored analysis is incomplete','Colored missing page');
RESET ROLE;
DELETE FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000203017';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','empty page aggregate');
RESET ROLE;
DELETE FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000203017';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('a',64),'00000000-0000-4000-8000-000000203013')$$,'55000','SwiftPress Guest B&W analysis results are inconsistent','file without analysis');
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203002',repeat('f',64),'00000000-0000-4000-8000-000000203013')$$,'28000',NULL,'get_guest_bw_print_analysis_results invalid credential');
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_configuration('00000000-0000-4000-8000-000000203002',repeat('f',64),'00000000-0000-4000-8000-000000203013')$$,'28000',NULL,'get_guest_bw_print_configuration invalid credential');
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203002',repeat('f',64),'00000000-0000-4000-8000-000000203003')$$,'28000',NULL,'get_guest_colored_print_configuration invalid credential');
RESET ROLE;
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES('00000000-0000-4000-8000-000000203022','00000000-0000-4000-8000-000000203001',extensions.crypt(repeat('d',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes');
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000203022',repeat('d',64),'00000000-0000-4000-8000-000000203013')$$,'P0002','SwiftPress Guest B&W analysis is unavailable','get_guest_bw_print_analysis_results wrong Guest');
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_configuration('00000000-0000-4000-8000-000000203022',repeat('d',64),'00000000-0000-4000-8000-000000203013')$$,'P0002','SwiftPress B&W configuration is unavailable','get_guest_bw_print_configuration wrong Guest');
SELECT extensions.throws_ok($$SELECT public.get_guest_colored_print_configuration('00000000-0000-4000-8000-000000203022',repeat('d',64),'00000000-0000-4000-8000-000000203003')$$,'P0002','SwiftPress Colored configuration is unavailable','get_guest_colored_print_configuration wrong Guest');
RESET ROLE;
SELECT * FROM extensions.finish();
ROLLBACK;
