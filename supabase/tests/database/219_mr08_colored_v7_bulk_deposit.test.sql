-- MR-08 V7 bulk deposit uses the frozen MR-02 synthetic A5 fixture without rewriting any locked evidence.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000219001','V7 payment synthetic branch','Test 219',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000219001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000219011','authenticated','authenticated','v7-payment@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000219011','V7 payment customer','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,colored_paper_stock,quantity,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000219101','00000000-0000-4000-8000-000000219001','00000000-0000-4000-8000-000000219011','colored_print','registered','draft','a5','c2s_glossy_120',200,now());
CREATE FUNCTION pg_temp.v7_payload(mode text,coverage numeric,base numeric,classification text) RETURNS jsonb LANGUAGE sql AS $f$
SELECT jsonb_build_object('algorithm_version','colored-printable-color-v7','commercial_tier_policy','colored-v7-mr02-visual-only-bw-text-v1','commercial_pricing_mode',mode,'commercial_pricing_family',CASE mode WHEN 'blank' THEN 'blank' WHEN 'bw_text' THEN 'bw' ELSE 'colored' END,
'page_classification',classification,'color_detection_state',CASE WHEN classification='ACTUAL_COLOR' THEN 'DETECTED' ELSE 'NOT_DETECTED' END,'is_blank',mode='blank','pricing_family',CASE classification WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END,
'commercial_coverage_pct',CASE WHEN mode='bw_text' THEN base ELSE coverage END,'bw_text_base_coverage_pct',base,'bw_text_tier_code',CASE WHEN base<=20 THEN 'bw_minimum' WHEN base<=35 THEN 'bw_quarter' WHEN base<=50 THEN 'bw_half' ELSE 'bw_whole' END,
'colored_coverage_pct',CASE WHEN classification='ACTUAL_COLOR' THEN 15 ELSE 0 END,'colored_pricing_coverage_pct',coverage,'colored_tier_code',CASE WHEN mode='blank' THEN 'colored_blank' WHEN coverage<=17.29 THEN 'colored_minimum' WHEN coverage<=26.73 THEN 'colored_quarter' WHEN coverage<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END,
'visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_state','NOT_DETECTED','logo_coverage_pct',0,
'evidence',jsonb_build_object('exact_white_pixel_count',10000-(coverage*100)::bigint-CASE WHEN mode='blank' THEN 0 ELSE 500 END,'pricing_qualifying_pixel_count',(coverage*100)::bigint,'excluded_native_near_black_text_pixel_count',CASE WHEN mode='blank' THEN 0 ELSE 500 END,'commercial_render_pixel_count',10000,'commercial_visual_pixel_count',(coverage*100)::bigint,'native_text_line_count',CASE WHEN mode='blank' THEN 0 ELSE 6 END,'paragraph_gap_count',2));
$f$;

CREATE TEMP TABLE payment_pages219(file_id uuid,analysis_id uuid,seq integer,payload jsonb,coverage numeric,tier_code text);
INSERT INTO payment_pages219 VALUES
('00000000-0000-4000-8000-000000219201','00000000-0000-4000-8000-000000219301',1,pg_temp.v7_payload('colored_visual',20,0,'ACTUAL_COLOR'),20,'colored_quarter'),
('00000000-0000-4000-8000-000000219202','00000000-0000-4000-8000-000000219302',2,pg_temp.v7_payload('bw_text',0,35,'MONOCHROME'),0,'colored_minimum');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,'00000000-0000-4000-8000-000000219101',seq,'registered','synthetic-'||seq||'.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/219/synthetic-'||seq||'.pdf',1,'valid' FROM payment_pages219;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at)
SELECT analysis_id,file_id,'colored_print','processing','afa-v7-payment-test','{}',now() FROM payment_pages219;
-- Mirror Test 209's rollback-scoped fixture setup; no lasting grant or table write.
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,
'{"algorithm_version":"colored-printable-color-v7","commercial_tier_policy":"colored-v7-mr02-visual-only-bw-text-v1"}',
jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=p.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',payload))::text),'V7 synthetic page '||seq||' completes') FROM payment_pages219 p;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000219011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000219101')$$,'V7 two-page A5 draft costs through customer authority');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000219101')$$,'V7 customer Proceed locks authoritative snapshot');
RESET ROLE;
CREATE TEMP TABLE locked219 AS SELECT calculation_snapshot,calculation_snapshot::text AS snapshot_bytes,total_amount,quantity,paper_size,colored_paper_stock FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000219101';
CREATE TEMP TABLE costs219 AS SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) AS items FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000219101';
SELECT is((SELECT total_amount FROM locked219),2200::numeric,'V7 locked total is (8 Colored + 3 B&W text) times 200 copies');
SELECT is((SELECT calculation_snapshot->>'version' FROM locked219),'7','exact V7 snapshot version');
SELECT is((SELECT calculation_snapshot->>'algorithm_version' FROM locked219),'colored-printable-color-v7','exact V7 snapshot algorithm');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000219101' AND document_print_rate_id IS NOT NULL),2::bigint,'both page components retain immutable rate references');
CREATE TEMP TABLE payment219(id uuid); GRANT SELECT,INSERT ON payment219 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000219011","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-4000-8000-000000219101','installments')$$,'V7 locked 200-copy quote permits protected installment selection');
INSERT INTO payment219 SELECT (public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000219101')->>'payment_id')::uuid;
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM payment219),'cs_colored219v7','https://checkout.paymongo.com/colored219v7')$$,'V7 deposit checkout attached through customer authority');
RESET ROLE;
SELECT set_config('request.jwt.claims','',true);
CREATE TEMP TABLE finalized219(result jsonb);
GRANT SELECT,INSERT ON finalized219 TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO finalized219 SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment219),'cs_colored219v7','pay_colored219v7',110000,now(),'evt_colored219v7',false);
RESET ROLE;
SELECT is((SELECT result->>'status' FROM finalized219),'successful','exact V7 provider confirmation succeeds');
SELECT is((SELECT result->>'already_finalized' FROM finalized219),'false','first confirmation is newly finalized');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),1::bigint,'exactly one valid order');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000219101'),'converted','authorized submission transition completes');
SELECT is((SELECT status::text FROM public.payments WHERE id=(SELECT id FROM payment219)),'successful','payment marked successful');
SELECT is((SELECT amount*100 FROM public.payments WHERE id=(SELECT id FROM payment219)),110000::numeric,'provider centavos equal locked payment amount');
SELECT is((SELECT metadata->>'provider_payment_id' FROM public.payments WHERE id=(SELECT id FROM payment219)),'pay_colored219v7','trusted provider payment evidence retained');
SELECT is((SELECT metadata->>'provider_event_id' FROM public.payments WHERE id=(SELECT id FROM payment219)),'evt_colored219v7','trusted provider event evidence retained');
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000219101'),(SELECT calculation_snapshot FROM locked219),'locked snapshot JSONB remains logically identical');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000219101'),(SELECT snapshot_bytes FROM locked219),'canonical locked snapshot text remains byte-identical');
SELECT is((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000219101'),(SELECT items FROM costs219),'all price components, quantities and immutable rate references unchanged');
SELECT is((SELECT paper_size::text FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),'a5','order preserves A5 selector');
SELECT is((SELECT quantity FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),200,'order preserves 200 copies');
SELECT is((SELECT pricing_snapshot->>'paper_stock' FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),'c2s_glossy_120','order preserves exact A5 stock');
SELECT is((SELECT pricing_snapshot->'cost_items' FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),(SELECT items FROM costs219),'order embeds exact locked components and rate IDs');
SELECT is((SELECT status::text FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),'confirmed','existing order transition remains Confirmed');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT (result->>'order_id')::uuid FROM finalized219)),1::bigint,'one queue entry created');
CREATE TEMP TABLE payment_after219 AS SELECT to_jsonb(p) AS state FROM public.payments p WHERE id=(SELECT id FROM payment219);
CREATE TEMP TABLE repeated219(result jsonb);
GRANT SELECT,INSERT ON repeated219 TO service_role;
SET LOCAL ROLE service_role;
INSERT INTO repeated219 SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment219),'cs_colored219v7','pay_colored219v7',110000,now(),'evt_colored219v7',false);
RESET ROLE;
SELECT is((SELECT result->>'already_finalized' FROM repeated219),'true','repeat returns established idempotent result');
SELECT is((SELECT result->>'order_id' FROM repeated219),(SELECT result->>'order_id' FROM finalized219),'repeat returns same order');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),1::bigint,'repeat creates no additional order');
SELECT is((SELECT to_jsonb(p) FROM public.payments p WHERE id=(SELECT id FROM payment219)),(SELECT state FROM payment_after219),'repeat does not modify successful payment or charge evidence');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000219101'),(SELECT snapshot_bytes FROM locked219),'repeat leaves locked snapshot byte-identical');
SELECT is((SELECT total_amount FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000219101'),2200::numeric,'canonical V7 order retains entire locked amount after partial payment');
SELECT is((SELECT amount FROM public.payments WHERE id=(SELECT id FROM payment219)),1100::numeric,'V7 deposit receipt is exactly half the locked quotation');
SELECT * FROM finish();
ROLLBACK;
