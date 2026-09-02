BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(63);

SELECT ok(EXISTS(SELECT 1 FROM pg_enum WHERE enumtypid='public.coverage_trigger'::regtype AND enumlabel='blank_content'),'blank_content coverage trigger exists');
SELECT is((SELECT count(*) FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'),1::bigint,'bw_blank tier exists exactly once');
SELECT is((SELECT trigger_type::text FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'),'blank_content','bw_blank uses blank_content');
SELECT ok((SELECT minimum_coverage_pct IS NULL AND maximum_coverage_pct IS NULL FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'),'bw_blank has no percentage endpoints');
SELECT ok((SELECT is_active AND NOT is_provisional FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'),'bw_blank is active and non-provisional');
SELECT is((SELECT sort_order FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'),5::smallint,'bw_blank sorts before ordinary B&W percentage tiers');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_blank' AND rate_record.is_active),0.00::numeric,'trusted active bw_blank rate is PHP 0.00');
SELECT is((SELECT minimum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'),0.00::numeric,'Minimum still begins at 0.00');
SELECT is((SELECT maximum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'),25.00::numeric,'Minimum still ends at 25.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_minimum' AND rate_record.is_active),1.50::numeric,'Minimum remains PHP 1.50');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'Blank architecture keeps exactly 40 application tables');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.document_print_rates'::regclass AND conname='document_print_rates_amount_nonnegative_check'),'document rate structural floor is nonnegative');

SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,-0.01,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'23514',NULL,'negative document rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,true FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'$$,'23514',NULL,'active zero Minimum rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'$$,'23514',NULL,'inactive zero Minimum rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_quarter'$$,'23514',NULL,'zero Quarter rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_half'$$,'23514',NULL,'zero Half rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_whole'$$,'23514',NULL,'zero Whole rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_visual_low'$$,'23514',NULL,'zero visual rate is rejected');
SELECT throws_ok($$INSERT INTO public.document_print_rates(service_code,coverage_tier_id,amount,is_active) SELECT 'bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_logo'$$,'23514',NULL,'zero logo rate is rejected');
SELECT lives_ok($$INSERT INTO public.document_print_rates(id,service_code,coverage_tier_id,amount,is_active) SELECT '00000000-0000-0000-0000-000000530401','bw_print',id,0.00,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'inactive zero blank-content rate is accepted');
SELECT lives_ok($$INSERT INTO public.document_print_rates(id,service_code,coverage_tier_id,amount,is_active) SELECT '00000000-0000-0000-0000-000000530402','bw_print',id,2.25,false FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_quarter'$$,'positive ordinary document rate remains accepted');

SELECT throws_ok($$UPDATE public.coverage_tiers SET trigger_type='percentage_range',minimum_coverage_pct=0,maximum_coverage_pct=0,is_active=false WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'23514',NULL,'zero-rated blank tier cannot become percentage_range');
SELECT throws_ok($$UPDATE public.coverage_tiers SET trigger_type='graphic_presence' WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'23514',NULL,'zero-rated blank tier cannot become graphic_presence');
SELECT throws_ok($$UPDATE public.coverage_tiers SET trigger_type='minimum_text' WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'23514',NULL,'zero-rated blank tier cannot become minimum_text');
SELECT throws_ok($$UPDATE public.coverage_tiers SET service_code='colored_print' WHERE service_code='bw_print' AND tier_code='bw_blank'$$,'23514',NULL,'zero-rated blank tier cannot be reassigned away from its rate service');

SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.validate_document_rate()'::regprocedure),'swiftpress_function_owner','document-rate validator owner is preserved');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.validate_document_rate()'::regprocedure),'document-rate validator remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.validate_document_rate()'::regprocedure),'search_path=pg_catalog','document-rate validator keeps safe search_path');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc AS function_record CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))) AS privilege_record WHERE function_record.oid='public.validate_document_rate()'::regprocedure AND privilege_record.grantee=0 AND privilege_record.privilege_type='EXECUTE'),'PUBLIC cannot execute document-rate validator');
SELECT ok(NOT has_function_privilege('anon','public.validate_document_rate()','EXECUTE'),'anon cannot execute document-rate validator');
SELECT ok(NOT has_function_privilege('authenticated','public.validate_document_rate()','EXECUTE'),'authenticated cannot execute document-rate validator directly');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.validate_coverage_range()'::regprocedure),'swiftpress_function_owner','coverage-tier validator owner is preserved');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.validate_coverage_range()'::regprocedure),'coverage-tier validator remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.validate_coverage_range()'::regprocedure),'search_path=pg_catalog','coverage-tier validator keeps safe search_path');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc AS function_record CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))) AS privilege_record WHERE function_record.oid='public.validate_coverage_range()'::regprocedure AND privilege_record.grantee=0 AND privilege_record.privilege_type='EXECUTE'),'PUBLIC cannot execute coverage-tier validator');
SELECT ok(NOT has_function_privilege('authenticated','public.validate_coverage_range()','EXECUTE'),'authenticated cannot execute coverage-tier validator directly');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'swiftpress_registered_order_owner','Blank-aware ACC retains isolated owner');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'Blank-aware ACC remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'search_path=pg_catalog','Blank-aware ACC keeps safe search_path');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc AS function_record CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))) AS privilege_record WHERE function_record.oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure AND privilege_record.grantee=0 AND privilege_record.privilege_type='EXECUTE'),'PUBLIC cannot execute Blank-aware ACC');
SELECT ok(NOT has_function_privilege('anon','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE'),'anon cannot execute Blank-aware ACC');
SELECT ok(has_function_privilege('authenticated','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE'),'authenticated retains protected ACC execution');

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-0000-0000-000000530001','B&W Blank Branch 053','Synthetic Address 053',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000530011','authenticated','authenticated','bw-blank-053@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-0000-0000-000000530011','Synthetic B&W Customer 053','customer',NULL,true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-0000-0000-000000530101','00000000-0000-0000-0000-000000530001','00000000-0000-0000-0000-000000530011','bw_print','registered','draft','a4',3,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000530201','00000000-0000-0000-0000-000000530101',1,'registered','synthetic-mixed-blank.pdf','application/pdf','pdf',2048,repeat('d',64),repeat('d',64),'order-files','test/053/synthetic.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000530301','00000000-0000-0000-0000-000000530201','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-0000-0000-000000530301',configured.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,configured.has_graphic,configured.black_coverage,0,configured.payload
FROM (VALUES
  (1,'bw_blank',false,0.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'bw_minimum',false,0.01::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) AS configured(page_number,tier_code,has_graphic,black_coverage,payload)
JOIN public.coverage_tiers AS tier_record ON tier_record.service_code='bw_print' AND tier_record.tier_code=configured.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000530011","role":"authenticated"}',true);
UPDATE public.file_page_analyses
SET analysis_payload=analysis_payload || '{"visual_content_state":"DETECTED","visual_content_union_pct":30}'::jsonb
WHERE file_analysis_id='00000000-0000-0000-0000-000000530301' AND page_number=1;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000530101')$$,'55000','SwiftPress B&W v8 pricing evidence is incomplete or inconsistent','ACC rejects incoherent Blank surcharge evidence');
RESET ROLE;
UPDATE public.file_page_analyses
SET analysis_payload=analysis_payload || '{"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0}'::jsonb
WHERE file_analysis_id='00000000-0000-0000-0000-000000530301' AND page_number=1;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000530101')$$,'mixed Blank and Minimum document calculates authoritatively');
RESET ROLE;

SELECT is((SELECT total_pages FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101'),2,'Blank remains part of total page count');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101'),4.50::numeric,'mixed total charges only the nonblank Minimum page across three copies');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'classification'='bw_blank'),1::bigint,'Blank receives one truthful cost item');
SELECT ok((SELECT cost_record.document_print_rate_id=rate_record.id FROM public.submission_cost_items AS cost_record JOIN public.document_print_rates AS rate_record ON rate_record.id=cost_record.document_print_rate_id JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE cost_record.submission_id='00000000-0000-0000-0000-000000530101' AND tier_record.tier_code='bw_blank'),'Blank cost item uses the trusted bw_blank rate');
SELECT is((SELECT unit_amount FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'classification'='bw_blank'),0.00::numeric,'Blank unit amount is zero');
SELECT is((SELECT line_amount FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'classification'='bw_blank'),0.00::numeric,'Blank line amount is zero');
SELECT is((SELECT quantity FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'classification'='bw_blank'),3.0000::numeric,'Blank preserves copy quantity');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000530301' AND page_number=1) AND metadata->>'component'='visual_content'),0::bigint,'Blank receives no visual item');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000530301' AND page_number=1) AND metadata->>'component'='logo'),0::bigint,'Blank receives no logo item');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'component'='base'),2::bigint,'mixed document keeps both truthful page cost items');
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101')->>'version')::integer,4,'new calculation uses snapshot version 4');

SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000530101')$$,'Proceed locks the accepted Blank-aware total');
RESET ROLE;
SELECT ok((SELECT configuration_locked_at IS NOT NULL FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101'),'Blank-aware submission is locked');

UPDATE public.document_print_rates AS rate_record SET amount=1.75
FROM public.coverage_tiers AS tier_record
WHERE tier_record.id=rate_record.coverage_tier_id AND tier_record.service_code='bw_print'
  AND tier_record.tier_code='bw_minimum' AND rate_record.is_active;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101'),4.50::numeric,'later nonblank rate change does not rewrite locked total');
SELECT is((SELECT unit_amount FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000530101' AND metadata->>'component'='base' AND metadata->>'classification'='bw_minimum'),1.50::numeric,'locked nonblank cost-item snapshot remains unchanged');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000530101')$$,'P0002',NULL,'locked v8 submission cannot be recalculated');
RESET ROLE;
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530101')->>'version')::integer,4,'locked snapshot remains version 4');

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at,configuration_locked_at,calculation_snapshot)
VALUES('00000000-0000-0000-0000-000000530102','00000000-0000-0000-0000-000000530001','00000000-0000-0000-0000-000000530011','bw_print','registered','payment_pending','a4',1,1.50,0,0,1.50,now(),now(),'{"version":2,"total_amount":1.50}'::jsonb);
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000530102')->>'version')::integer,2,'existing locked version-2 snapshot remains historical and untouched');

SELECT * FROM finish();
ROLLBACK;
