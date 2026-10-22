BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000226001','V8 synthetic branch','Test 226',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000226001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-4000-8000-000000226011','authenticated','authenticated','v7-customer@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000226011','V8 customer','customer',true);
CREATE TEMP TABLE v8_cases(kind text PRIMARY KEY,submission_id uuid,file_id uuid,analysis_id uuid,payload jsonb,coverage numeric,tier_code text,paper_size public.paper_size,expected numeric,session_id uuid,access_token text);
CREATE FUNCTION pg_temp.v8_payload(mode text,coverage numeric,base numeric,classification text) RETURNS jsonb LANGUAGE sql AS $f$
SELECT jsonb_build_object('algorithm_version','colored-printable-color-v8','commercial_tier_policy','colored-v8-mr02-neutral-black-text-v1','commercial_pricing_mode',mode,'commercial_pricing_family',CASE mode WHEN 'blank' THEN 'blank' WHEN 'bw_text' THEN 'bw' ELSE 'colored' END,
'page_classification',classification,'color_detection_state',CASE WHEN classification='ACTUAL_COLOR' THEN 'DETECTED' ELSE 'NOT_DETECTED' END,'is_blank',mode='blank','pricing_family',CASE classification WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END,
'commercial_coverage_pct',CASE WHEN mode='bw_text' THEN base ELSE coverage END,'bw_text_base_coverage_pct',base,'bw_text_tier_code',CASE WHEN base<=20 THEN 'bw_minimum' WHEN base<=35 THEN 'bw_quarter' WHEN base<=50 THEN 'bw_half' ELSE 'bw_whole' END,
'colored_coverage_pct',CASE WHEN classification='ACTUAL_COLOR' THEN 15 ELSE 0 END,'colored_pricing_coverage_pct',coverage,'colored_tier_code',CASE WHEN mode='blank' THEN 'colored_blank' WHEN coverage<=17.29 THEN 'colored_minimum' WHEN coverage<=26.73 THEN 'colored_quarter' WHEN coverage<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END,
'visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_state','NOT_DETECTED','logo_coverage_pct',0,
'evidence',jsonb_build_object('commercial_pixel_policy','native-neutral-black-exclusion-source-rgb-v1','commercial_content_pixel_count',(coverage*100)::bigint,'exact_white_pixel_count',10000-(coverage*100)::bigint-CASE WHEN mode='blank' THEN 0 ELSE 500 END,'pricing_qualifying_pixel_count',(coverage*100)::bigint,'excluded_native_near_black_text_pixel_count',CASE WHEN mode='blank' THEN 0 ELSE 500 END,'commercial_render_pixel_count',10000,'commercial_visual_pixel_count',(coverage*100)::bigint,'native_text_line_count',CASE WHEN mode='blank' THEN 0 ELSE 6 END,'paragraph_gap_count',2));
$f$;
INSERT INTO v8_cases VALUES('text','00000000-0000-4000-8000-000000226101','00000000-0000-4000-8000-000000226201','00000000-0000-4000-8000-000000226301',pg_temp.v8_payload('bw_text',0,35,'MONOCHROME'),0,'colored_minimum','a4',3,NULL,NULL);
INSERT INTO v8_cases VALUES('text_min','00000000-0000-4000-8000-000000226102','00000000-0000-4000-8000-000000226202','00000000-0000-4000-8000-000000226302',pg_temp.v8_payload('bw_text',0,0,'MONOCHROME'),0,'colored_minimum','short',1.5,NULL,NULL);
INSERT INTO v8_cases VALUES('text_half','00000000-0000-4000-8000-000000226103','00000000-0000-4000-8000-000000226203','00000000-0000-4000-8000-000000226303',pg_temp.v8_payload('bw_text',0,42.68,'MONOCHROME'),0,'colored_minimum','long',4.5,NULL,NULL);
INSERT INTO v8_cases VALUES('text_whole','00000000-0000-4000-8000-000000226104','00000000-0000-4000-8000-000000226204','00000000-0000-4000-8000-000000226304',pg_temp.v8_payload('bw_text',0,55,'MONOCHROME'),0,'colored_minimum','a4',6,NULL,NULL);
INSERT INTO v8_cases VALUES('grayscale','00000000-0000-4000-8000-000000226105','00000000-0000-4000-8000-000000226205','00000000-0000-4000-8000-000000226305',pg_temp.v8_payload('colored_visual',20,0,'MONOCHROME'),20,'colored_quarter','a4',8,NULL,NULL);
INSERT INTO v8_cases VALUES('bw_image','00000000-0000-4000-8000-000000226106','00000000-0000-4000-8000-000000226206','00000000-0000-4000-8000-000000226306',pg_temp.v8_payload('colored_visual',20,0,'MONOCHROME'),20,'colored_quarter','short',8,NULL,NULL);
INSERT INTO v8_cases VALUES('color_graphic','00000000-0000-4000-8000-000000226107','00000000-0000-4000-8000-000000226207','00000000-0000-4000-8000-000000226307',pg_temp.v8_payload('colored_visual',20,0,'ACTUAL_COLOR'),20,'colored_quarter','long',8,NULL,NULL);
INSERT INTO v8_cases VALUES('mixed','00000000-0000-4000-8000-000000226108','00000000-0000-4000-8000-000000226208','00000000-0000-4000-8000-000000226308',pg_temp.v8_payload('colored_visual',20,0,'ACTUAL_COLOR'),20,'colored_quarter','a4',8,NULL,NULL);
INSERT INTO v8_cases VALUES('logo','00000000-0000-4000-8000-000000226109','00000000-0000-4000-8000-000000226209','00000000-0000-4000-8000-000000226309',pg_temp.v8_payload('colored_visual',1,0,'MONOCHROME'),1,'colored_minimum','a4',5,NULL,NULL);
INSERT INTO v8_cases VALUES('tiny_visual','00000000-0000-4000-8000-000000226110','00000000-0000-4000-8000-000000226210','00000000-0000-4000-8000-000000226310',pg_temp.v8_payload('colored_visual',0.01,0,'MONOCHROME'),0.01,'colored_minimum','a5',5,NULL,NULL);

-- Rollback-only test authority for this exact internal helper.
CREATE TEMP TABLE helper_authority_226 AS SELECT p.proacl,m.set_option,m.inherit_option,m.admin_option
 FROM pg_proc p LEFT JOIN pg_auth_members m ON m.roleid=p.proowner
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE p.oid='public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text)'::regprocedure;
SELECT ok(NOT has_function_privilege(r,'public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text)','EXECUTE'),'V8 internal evidence helper denies '||r) FROM unnest(ARRAY['anon','authenticated','service_role']) r;
GRANT swiftpress_colored_cost_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_colored_cost_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text) TO postgres;
RESET ROLE;
SELECT ok(public.swiftpress_colored_v8_evidence_valid(payload,coverage,tier_code),kind||': synthetic commercial evidence validates') FROM v8_cases;
SELECT ok(NOT public.swiftpress_colored_v8_evidence_valid(payload||'{"commercial_tier_policy":"wrong"}',coverage,tier_code),kind||': wrong policy rejected') FROM v8_cases;
SELECT ok(NOT public.swiftpress_colored_v8_evidence_valid(jsonb_set(payload,'{evidence,commercial_visual_pixel_count}','9999'),coverage,tier_code),kind||': wrong visual count rejected') FROM v8_cases;
SELECT ok(public.swiftpress_colored_v8_evidence_valid(pg_temp.v8_payload('blank',0,0,'BLANK'),0,'colored_blank'),'genuine blank evidence validates');
SELECT ok(NOT public.swiftpress_colored_v8_evidence_valid(pg_temp.v8_payload('bw_text',0,0,'MONOCHROME')||'{"commercial_pricing_mode":"blank"}',0,'colored_blank'),'nonblank text cannot become free');
SET LOCAL ROLE swiftpress_colored_cost_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_226;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_colored_cost_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_226) FROM pg_proc WHERE oid='public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text)'::regprocedure),'exact helper ACL restored');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,colored_paper_stock,quantity,branch_locked_at)
SELECT submission_id,'00000000-0000-4000-8000-000000226001','00000000-0000-4000-8000-000000226011','colored_print','registered','draft',paper_size,CASE WHEN paper_size='a5' THEN 'c2s_glossy_120'::public.colored_paper_stock ELSE NULL END,1,now() FROM v8_cases;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'registered',kind||'.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/226/'||kind||'.pdf',1,'valid' FROM v8_cases;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at) SELECT analysis_id,file_id,'colored_print','processing','afa-v7-test','{}',now() FROM v8_cases;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb),public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
SELECT throws_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v8","commercial_tier_policy":"colored-v8-mr02-neutral-black-text-v1"}',jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(c.payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',jsonb_set(payload,'{evidence,commercial_visual_pixel_count}','9999')))::text),'22023',NULL,'completion rejects tampered V8 evidence') FROM v8_cases c WHERE kind='mixed';
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v8","commercial_tier_policy":"colored-v8-mr02-neutral-black-text-v1"}',jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(c.payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',payload))::text),kind||': Registered completion accepts V8') FROM v8_cases c;
GRANT SELECT,INSERT,UPDATE ON v8_cases TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000226011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.get_registered_customer_colored_print_configuration(%L::uuid)',submission_id),kind||': Registered configuration read accepts V8') FROM v8_cases;
SELECT lives_ok(format('SELECT public.set_registered_customer_colored_print_configuration(%L::uuid,%L::public.paper_size,%L::public.colored_paper_stock,1,''none'',NULL,''[]''::jsonb)',submission_id,paper_size,CASE WHEN paper_size='a5' THEN 'c2s_glossy_120' ELSE NULL END),kind||': Registered preferences save accepts V8') FROM v8_cases;
SELECT lives_ok(format('SELECT public.calculate_registered_customer_colored_print_cost(%L::uuid)',submission_id),kind||': Registered costing succeeds') FROM v8_cases;
SELECT is((public.get_registered_customer_colored_print_cost_preview(submission_id)->>'total_amount')::numeric,expected,kind||': exact approved charge') FROM v8_cases;
SELECT is(public.get_registered_customer_colored_print_cost_preview(submission_id)->'calculation_snapshot'->>'version','8',kind||': new snapshot version') FROM v8_cases;
SELECT is(public.get_registered_customer_colored_print_analysis_results(submission_id)->'files'->0->'analysis'->'pages'->0->>'commercial_pricing_mode',payload->>'commercial_pricing_mode',kind||': Registered result reader exposes commerce separately') FROM v8_cases;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=c.submission_id AND item_type='document_page'),1::bigint,kind||': exactly one page charge') FROM v8_cases c;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.submission_cost_items ci JOIN public.document_print_rates r ON r.id=ci.document_print_rate_id JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id WHERE ci.submission_id=c.submission_id AND t.tier_code IN('bw_visual_low','bw_visual_high','bw_logo')),kind||': no historical surcharge used') FROM v8_cases c;
-- Every Registered case is reproduced through Guest authority, same paper size.
CREATE TEMP TABLE v8_registered AS SELECT * FROM v8_cases;
GRANT SELECT ON v8_registered TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
UPDATE v8_cases SET session_id=s.session_id,access_token=s.access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000226001') s;
UPDATE v8_cases SET submission_id=public.create_guest_submission(session_id,access_token,'colored_print');
RESET ROLE;
UPDATE v8_cases SET file_id=gen_random_uuid(),analysis_id=gen_random_uuid();
UPDATE public.order_submissions s SET branch_locked_at=now(),paper_size=c.paper_size,colored_paper_stock=CASE WHEN c.paper_size='a5' THEN 'c2s_glossy_120'::public.colored_paper_stock ELSE NULL END,quantity=1 FROM v8_cases c WHERE s.id=c.submission_id;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'walk_in_temporary',kind||'.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','test/226/guest-'||kind||'.pdf',1,'valid' FROM v8_cases;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at) SELECT analysis_id,file_id,'colored_print','processing','afa-v7-test','{}',now() FROM v8_cases;
SELECT lives_ok(format('SELECT public.complete_guest_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,'{"algorithm_version":"colored-printable-color-v8","commercial_tier_policy":"colored-v8-mr02-neutral-black-text-v1"}',jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=c.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(c.payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',payload))::text),kind||': Guest completion accepts V8') FROM v8_cases c;
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.get_guest_colored_print_configuration(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),kind||': Guest configuration read accepts V8') FROM v8_cases;
SELECT lives_ok(format('SELECT public.set_guest_colored_print_configuration(%L::uuid,%L,%L::uuid,%L::public.paper_size,%L::public.colored_paper_stock,1,''none'',NULL,''[]''::jsonb)',session_id,access_token,submission_id,paper_size,CASE WHEN paper_size='a5' THEN 'c2s_glossy_120' ELSE NULL END),kind||': Guest preferences save accepts V8') FROM v8_cases;
SELECT lives_ok(format('SELECT public.calculate_guest_colored_print_cost(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),kind||': Guest costing succeeds') FROM v8_cases;
SELECT is((public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->>'total_amount')::numeric,expected,kind||': Guest and Registered parity') FROM v8_cases;
SELECT is(public.get_guest_colored_print_analysis_results(session_id,access_token,submission_id)->'files'->0->'analysis'->'pages'->0->>'commercial_pricing_mode',payload->>'commercial_pricing_mode',kind||': Guest result reader exposes commercial mode') FROM v8_cases;
RESET ROLE;
SELECT ok(has_function_privilege('service_role','public.get_file_analyzer_colored_commercial_policy()','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_file_analyzer_colored_commercial_policy()','EXECUTE'),'capability is service-role-only');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text)','EXECUTE'),'commercial evidence helper is internal');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43::bigint,'table contract includes two MR04 tables (43)');
-- A real blank companion page contributes zero while preserving printable text.
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000226299',(SELECT submission_id FROM v8_registered WHERE kind='text'),2,'registered','blank.pdf','application/pdf','pdf',1024,repeat('c',64),repeat('c',64),'order-files','test/226/blank.pdf',1,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at) VALUES('00000000-0000-4000-8000-000000226399','00000000-0000-4000-8000-000000226299','colored_print','processing','afa-v7-test','{}',now());
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)','00000000-0000-4000-8000-000000226399','{"algorithm_version":"colored-printable-color-v8","commercial_tier_policy":"colored-v8-mr02-neutral-black-text-v1"}',jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE tier_code='colored_blank' AND service_code='colored_print'),'black_coverage_pct',0,'colored_coverage_pct',0,'colored_pricing_coverage_pct',0,'analysis_payload',pg_temp.v8_payload('blank',0,0,'BLANK')))::text),'blank companion completion');
GRANT SELECT ON v8_registered TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000226011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost((SELECT submission_id FROM v8_registered WHERE kind='text'))$$,'text and blank companion cost safely');
SELECT is((public.get_registered_customer_colored_print_cost_preview((SELECT submission_id FROM v8_registered WHERE kind='text'))->>'total_amount')::numeric,3::numeric,'blank companion adds zero');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-4000-8000-000000226399') AND unit_amount=0),1::bigint,'blank has one fixed-zero page row');
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"colored-printable-color-v5"') WHERE file_analysis_id='00000000-0000-4000-8000-000000226399';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_colored_print_cost((SELECT submission_id FROM v8_registered WHERE kind='text'))$$,'55000',NULL,'mixed historical/new evidence fails without repricing');
RESET ROLE;
UPDATE public.file_page_analyses SET analysis_payload=jsonb_set(analysis_payload,'{algorithm_version}','"colored-printable-color-v8"') WHERE file_analysis_id='00000000-0000-4000-8000-000000226399';
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.proceed_registered_customer_colored_print_submission(%L::uuid)',submission_id),kind||': V8 Registered snapshot locks') FROM v8_registered;
SELECT is(public.get_registered_customer_colored_print_cost_preview(submission_id)->>'status','payment_pending',kind||': V8 locked Registered preview remains readable') FROM v8_registered;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.proceed_guest_colored_print_submission(%L::uuid,%L,%L::uuid)',session_id,access_token,submission_id),kind||': V8 Guest snapshot locks') FROM v8_cases;
SELECT is(public.get_guest_colored_print_cost_preview(session_id,access_token,submission_id)->>'status','payment_pending',kind||': V8 locked Guest preview remains readable') FROM v8_cases;
RESET ROLE;
SELECT ok((SELECT bool_and(prosrc LIKE '%pg_advisory_xact_lock_shared%swiftpress:super-admin:global-configuration%') FROM pg_proc WHERE proname IN('calculate_bw_print_cost_engine','calculate_colored_print_cost_engine','calculate_registered_customer_colored_print_cost_engine')),'all document cost consumers coordinate with pricing changes');
SELECT * FROM finish();
ROLLBACK;
