-- MR-02 focused Registered V8 PayMongo finalization; synthetic, rollback-only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000227001','V8 payment synthetic branch','Test 227',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000227001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000227011','authenticated','authenticated','v7-payment@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000227011','V8 payment customer','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,colored_paper_stock,quantity,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000227101','00000000-0000-4000-8000-000000227001','00000000-0000-4000-8000-000000227011','colored_print','registered','draft','a5','c2s_glossy_120',3,now());
CREATE FUNCTION pg_temp.v8_payload(mode text,coverage numeric,base numeric,classification text) RETURNS jsonb LANGUAGE sql AS $f$
SELECT jsonb_build_object('algorithm_version','colored-printable-color-v8','commercial_tier_policy','colored-v8-mr02-neutral-black-text-v1','commercial_pricing_mode',mode,'commercial_pricing_family',CASE mode WHEN 'blank' THEN 'blank' WHEN 'bw_text' THEN 'bw' ELSE 'colored' END,
'page_classification',classification,'color_detection_state',CASE WHEN classification='ACTUAL_COLOR' THEN 'DETECTED' ELSE 'NOT_DETECTED' END,'is_blank',mode='blank','pricing_family',CASE classification WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END,
'commercial_coverage_pct',CASE WHEN mode='bw_text' THEN base ELSE coverage END,'bw_text_base_coverage_pct',base,'bw_text_tier_code',CASE WHEN base<=20 THEN 'bw_minimum' WHEN base<=35 THEN 'bw_quarter' WHEN base<=50 THEN 'bw_half' ELSE 'bw_whole' END,
'colored_coverage_pct',CASE WHEN classification='ACTUAL_COLOR' THEN 15 ELSE 0 END,'colored_pricing_coverage_pct',coverage,'colored_tier_code',CASE WHEN mode='blank' THEN 'colored_blank' WHEN coverage<=17.29 THEN 'colored_minimum' WHEN coverage<=26.73 THEN 'colored_quarter' WHEN coverage<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END,
'visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_state','NOT_DETECTED','logo_coverage_pct',0,
'evidence',jsonb_build_object('commercial_pixel_policy','native-neutral-black-exclusion-source-rgb-v1','commercial_content_pixel_count',(coverage*100)::bigint,'exact_white_pixel_count',10000-(coverage*100)::bigint-CASE WHEN mode='blank' THEN 0 ELSE 500 END,'pricing_qualifying_pixel_count',(coverage*100)::bigint,'excluded_native_near_black_text_pixel_count',CASE WHEN mode='blank' THEN 0 ELSE 500 END,'commercial_render_pixel_count',10000,'commercial_visual_pixel_count',(coverage*100)::bigint,'native_text_line_count',CASE WHEN mode='blank' THEN 0 ELSE 6 END,'paragraph_gap_count',2));
$f$;

CREATE TEMP TABLE payment_pages227(file_id uuid,analysis_id uuid,seq integer,payload jsonb,coverage numeric,tier_code text);
INSERT INTO payment_pages227 VALUES
('00000000-0000-4000-8000-000000227201','00000000-0000-4000-8000-000000227301',1,pg_temp.v8_payload('colored_visual',20,0,'ACTUAL_COLOR'),20,'colored_quarter'),
('00000000-0000-4000-8000-000000227202','00000000-0000-4000-8000-000000227302',2,pg_temp.v8_payload('bw_text',0,35,'MONOCHROME'),0,'colored_minimum');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,'00000000-0000-4000-8000-000000227101',seq,'registered','synthetic-'||seq||'.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/227/synthetic-'||seq||'.pdf',1,'valid' FROM payment_pages227;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at)
SELECT analysis_id,file_id,'colored_print','processing','afa-v7-payment-test','{}',now() FROM payment_pages227;
-- Mirror Test 209's rollback-scoped fixture setup; no lasting grant or table write.
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,
'{"algorithm_version":"colored-printable-color-v8","commercial_tier_policy":"colored-v8-mr02-neutral-black-text-v1"}',
jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=p.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',payload))::text),'V8 synthetic page '||seq||' completes') FROM payment_pages227 p;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000227011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000227101')$$,'V8 two-page A5 draft costs through customer authority');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000227101')$$,'V8 customer Proceed locks authoritative snapshot');
RESET ROLE;
CREATE TEMP TABLE locked227 AS SELECT calculation_snapshot,calculation_snapshot::text AS snapshot_bytes,total_amount,quantity,paper_size,colored_paper_stock FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000227101';
CREATE TEMP TABLE costs227 AS SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) AS items FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000227101';
SELECT is((SELECT total_amount FROM locked227),33::numeric,'V8 locked total is (8 Colored + 3 B&W text) times 3 copies');
SELECT is((SELECT calculation_snapshot->>'version' FROM locked227),'8','exact V8 snapshot version');
SELECT is((SELECT calculation_snapshot->>'algorithm_version' FROM locked227),'colored-printable-color-v8','exact V8 snapshot algorithm');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000227101' AND document_print_rate_id IS NOT NULL),2::bigint,'both page components retain immutable rate references');
SELECT set_config('request.jwt.claims','',true);
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key)
SELECT '00000000-0000-4000-8000-000000227401','00000000-0000-4000-8000-000000227101','00000000-0000-4000-8000-000000227001','gcash_online','pending',total_amount,'paymongo','cs_colored227v7','227-v7' FROM locked227;

-- Test invalid copies without ever mutating an immutable locked quotation.
SELECT is((SELECT source_pages FROM public.swiftpress_colored_snapshot_production_counts(jsonb_set(calculation_snapshot,'{version}','7'))) ,NULL::integer,'version/algorithm mismatch fails closed') FROM locked227;
SELECT is((SELECT source_pages FROM public.swiftpress_colored_snapshot_production_counts(jsonb_set(calculation_snapshot,'{page_analyses,0,analysis_payload,commercial_tier_policy}','"wrong"'))),NULL::integer,'malformed V8 snapshot policy fails closed') FROM locked227;
SELECT is((SELECT source_pages FROM public.swiftpress_colored_snapshot_production_counts(jsonb_set(calculation_snapshot,'{page_analyses,0,analysis_payload,evidence,commercial_content_pixel_count}','9999'))),NULL::integer,'malformed content count fails closed') FROM locked227;
SELECT is((SELECT source_pages FROM public.swiftpress_colored_snapshot_production_counts(calculation_snapshot)),2,'valid V8 snapshot production counts validate') FROM locked227;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
CREATE TEMP TABLE finalized227(result jsonb);
GRANT SELECT,INSERT ON finalized227 TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO finalized227 SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000227401','cs_colored227v7','pay_colored227v7',3300,now(),'evt_colored227v7',false);
RESET ROLE;
SELECT is((SELECT result->>'status' FROM finalized227),'successful','exact V8 provider confirmation succeeds');
SELECT is((SELECT result->>'already_finalized' FROM finalized227),'false','first confirmation is newly finalized');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),1::bigint,'exactly one valid order');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000227101'),'converted','authorized submission transition completes');
SELECT is((SELECT status::text FROM public.payments WHERE id='00000000-0000-4000-8000-000000227401'),'successful','payment marked successful');
SELECT is((SELECT amount*100 FROM public.payments WHERE id='00000000-0000-4000-8000-000000227401'),3300::numeric,'provider centavos equal locked payment amount');
SELECT is((SELECT metadata->>'provider_payment_id' FROM public.payments WHERE id='00000000-0000-4000-8000-000000227401'),'pay_colored227v7','trusted provider payment evidence retained');
SELECT is((SELECT metadata->>'provider_event_id' FROM public.payments WHERE id='00000000-0000-4000-8000-000000227401'),'evt_colored227v7','trusted provider event evidence retained');
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000227101'),(SELECT calculation_snapshot FROM locked227),'locked snapshot JSONB remains logically identical');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000227101'),(SELECT snapshot_bytes FROM locked227),'canonical locked snapshot text remains byte-identical');
SELECT is((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000227101'),(SELECT items FROM costs227),'all price components, quantities and immutable rate references unchanged');
SELECT is((SELECT paper_size::text FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),'a5','order preserves A5 selector');
SELECT is((SELECT quantity FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),3,'order preserves three copies');
SELECT is((SELECT pricing_snapshot->>'paper_stock' FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),'c2s_glossy_120','order preserves exact A5 stock');
SELECT is((SELECT pricing_snapshot->'cost_items' FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),(SELECT items FROM costs227),'order embeds exact locked components and rate IDs');
SELECT is((SELECT status::text FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),'confirmed','existing order transition remains Confirmed');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT (result->>'order_id')::uuid FROM finalized227)),1::bigint,'one queue entry created');
CREATE TEMP TABLE payment_after227 AS SELECT to_jsonb(p) AS state FROM public.payments p WHERE id='00000000-0000-4000-8000-000000227401';
CREATE TEMP TABLE repeated227(result jsonb);
GRANT SELECT,INSERT ON repeated227 TO service_role;
SET LOCAL ROLE service_role;
INSERT INTO repeated227 SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000227401','cs_colored227v7','pay_colored227v7',3300,now(),'evt_colored227v7',false);
RESET ROLE;
SELECT is((SELECT result->>'already_finalized' FROM repeated227),'true','repeat returns established idempotent result');
SELECT is((SELECT result->>'order_id' FROM repeated227),(SELECT result->>'order_id' FROM finalized227),'repeat returns same order');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000227101'),1::bigint,'repeat creates no additional order');
SELECT is((SELECT to_jsonb(p) FROM public.payments p WHERE id='00000000-0000-4000-8000-000000227401'),(SELECT state FROM payment_after227),'repeat does not modify successful payment or charge evidence');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000227101'),(SELECT snapshot_bytes FROM locked227),'repeat leaves locked snapshot byte-identical');
SELECT * FROM finish();
ROLLBACK;
