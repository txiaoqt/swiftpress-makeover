-- Architecture-requested additive evidence for Test 212: preserve wrong-amount funds and prevent locked snapshot mutation.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000220001','V7 payment synthetic branch','Test 220',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000220001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000220011','authenticated','authenticated','v7-payment@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000220011','V7 payment customer','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,colored_paper_stock,quantity,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000220101','00000000-0000-4000-8000-000000220001','00000000-0000-4000-8000-000000220011','colored_print','registered','draft','a5','c2s_glossy_120',3,now());
CREATE FUNCTION pg_temp.v7_payload(mode text,coverage numeric,base numeric,classification text) RETURNS jsonb LANGUAGE sql AS $f$
SELECT jsonb_build_object('algorithm_version','colored-printable-color-v7','commercial_tier_policy','colored-v7-mr02-visual-only-bw-text-v1','commercial_pricing_mode',mode,'commercial_pricing_family',CASE mode WHEN 'blank' THEN 'blank' WHEN 'bw_text' THEN 'bw' ELSE 'colored' END,
'page_classification',classification,'color_detection_state',CASE WHEN classification='ACTUAL_COLOR' THEN 'DETECTED' ELSE 'NOT_DETECTED' END,'is_blank',mode='blank','pricing_family',CASE classification WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END,
'commercial_coverage_pct',CASE WHEN mode='bw_text' THEN base ELSE coverage END,'bw_text_base_coverage_pct',base,'bw_text_tier_code',CASE WHEN base<=20 THEN 'bw_minimum' WHEN base<=35 THEN 'bw_quarter' WHEN base<=50 THEN 'bw_half' ELSE 'bw_whole' END,
'colored_coverage_pct',CASE WHEN classification='ACTUAL_COLOR' THEN 15 ELSE 0 END,'colored_pricing_coverage_pct',coverage,'colored_tier_code',CASE WHEN mode='blank' THEN 'colored_blank' WHEN coverage<=17.29 THEN 'colored_minimum' WHEN coverage<=26.73 THEN 'colored_quarter' WHEN coverage<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END,
'visual_content_state','NOT_DETECTED','visual_content_union_pct',0,'visual_surcharge_tier',NULL,'visual_only',false,'logo_state','NOT_DETECTED','logo_coverage_pct',0,
'evidence',jsonb_build_object('exact_white_pixel_count',10000-(coverage*100)::bigint-CASE WHEN mode='blank' THEN 0 ELSE 500 END,'pricing_qualifying_pixel_count',(coverage*100)::bigint,'excluded_native_near_black_text_pixel_count',CASE WHEN mode='blank' THEN 0 ELSE 500 END,'commercial_render_pixel_count',10000,'commercial_visual_pixel_count',(coverage*100)::bigint,'native_text_line_count',CASE WHEN mode='blank' THEN 0 ELSE 6 END,'paragraph_gap_count',2));
$f$;

CREATE TEMP TABLE payment_pages220(file_id uuid,analysis_id uuid,seq integer,payload jsonb,coverage numeric,tier_code text);
INSERT INTO payment_pages220 VALUES
('00000000-0000-4000-8000-000000220201','00000000-0000-4000-8000-000000220301',1,pg_temp.v7_payload('colored_visual',20,0,'ACTUAL_COLOR'),20,'colored_quarter'),
('00000000-0000-4000-8000-000000220202','00000000-0000-4000-8000-000000220302',2,pg_temp.v7_payload('bw_text',0,35,'MONOCHROME'),0,'colored_minimum');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,'00000000-0000-4000-8000-000000220101',seq,'registered','synthetic-'||seq||'.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/220/synthetic-'||seq||'.pdf',1,'valid' FROM payment_pages220;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at)
SELECT analysis_id,file_id,'colored_print','processing','afa-v7-payment-test','{}',now() FROM payment_pages220;
-- Mirror Test 209's rollback-scoped fixture setup; no lasting grant or table write.
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb) TO postgres;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
SELECT lives_ok(format('SELECT public.complete_registered_customer_file_analysis(%L::uuid,1,%L::jsonb,%L::jsonb)',analysis_id,
'{"algorithm_version":"colored-printable-color-v7","commercial_tier_policy":"colored-v7-mr02-visual-only-bw-text-v1"}',
jsonb_build_array(jsonb_build_object('page_number',1,'coverage_tier_id',(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code=p.tier_code AND is_active),'black_coverage_pct',5,'colored_coverage_pct',(payload->>'colored_coverage_pct')::numeric,'colored_pricing_coverage_pct',coverage,'analysis_payload',payload))::text),'V7 synthetic page '||seq||' completes') FROM payment_pages220 p;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000220011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-4000-8000-000000220101')$$,'V7 two-page A5 draft costs through customer authority');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000220101')$$,'V7 customer Proceed locks authoritative snapshot');
RESET ROLE;
CREATE TEMP TABLE locked220 AS SELECT calculation_snapshot,calculation_snapshot::text AS snapshot_bytes,total_amount,quantity,paper_size,colored_paper_stock FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000220101';
CREATE TEMP TABLE costs220 AS SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) AS items FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000220101';
SELECT is((SELECT total_amount FROM locked220),33::numeric,'V7 locked total is (8 Colored + 3 B&W text) times 3 copies');
SELECT is((SELECT calculation_snapshot->>'version' FROM locked220),'7','exact V7 snapshot version');
SELECT is((SELECT calculation_snapshot->>'algorithm_version' FROM locked220),'colored-printable-color-v7','exact V7 snapshot algorithm');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000220101' AND document_print_rate_id IS NOT NULL),2::bigint,'both page components retain immutable rate references');
CREATE TEMP TABLE payment220(id uuid); GRANT SELECT,INSERT ON payment220 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000220011","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
INSERT INTO payment220 SELECT (public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000220101')->>'payment_id')::uuid;
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM payment220),'cs_colored220v7','https://checkout.paymongo.com/colored220v7')$$,'V7 deposit checkout attached through customer authority');
RESET ROLE;
SELECT set_config('request.jwt.claims','',true);
CREATE TEMP TABLE evidence220(result jsonb); GRANT SELECT,INSERT ON evidence220 TO service_role;
CREATE TEMP TABLE attempt_before220 AS SELECT to_jsonb(p) AS row FROM public.payments p WHERE id=(SELECT id FROM payment220);
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{version}','6'::jsonb) WHERE id='00000000-0000-4000-8000-000000220101'$$,'55000','SwiftPress locked quotation and production evidence are immutable','exact Test 212 snapshot-version mutation is rejected before finalization');
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{algorithm_version}','"colored-printable-color-v99"'::jsonb) WHERE id='00000000-0000-4000-8000-000000220101'$$,'55000','SwiftPress locked quotation and production evidence are immutable','locked algorithm identity cannot be rewritten');
SELECT throws_ok($$UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{page_analyses,0,analysis_payload,evidence,commercial_visual_pixel_count}','9999'::jsonb) WHERE id='00000000-0000-4000-8000-000000220101'$$,'55000','SwiftPress locked quotation and production evidence are immutable','locked V7 evidence cannot be rewritten');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000220101'),(SELECT snapshot_bytes FROM locked220),'all failed mutations leave quote bytes intact');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_colored220v7','pay_bad220',3301,now(),'evt_bad220',NULL)$$,'22023',NULL,'NULL live-mode event cannot create a receipt');
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_different220','pay_bad220',3301,now(),'evt_bad220',false)$$,'55000',NULL,'wrong session cannot be accounted against an unrelated attempt');
INSERT INTO evidence220 SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_colored220v7','pay_wrong220',3301,now(),'evt_wrong220',false);
RESET ROLE;
SELECT is((SELECT result->>'exceptional_receipt' FROM evidence220),'true','verified 3301 centavos against locked 3300 is preserved as exceptional evidence');
SELECT is((SELECT result->>'order_id' FROM evidence220),NULL::text,'wrong amount cannot create a canonical paid order');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000220101'),0::bigint,'wrong amount admits no canonical order');
SELECT is((SELECT to_jsonb(p) FROM public.payments p WHERE id=(SELECT id FROM payment220)),(SELECT row FROM attempt_before220),'originating pending attempt remains unchanged');
SELECT is((SELECT calculation_snapshot::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000220101'),(SELECT snapshot_bytes FROM locked220),'retained money never changes locked quotation');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000220101'),'payment_pending','wrong amount leaves original submission unconverted');
SELECT is((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM public.submission_cost_items c WHERE submission_id='00000000-0000-4000-8000-000000220101'),(SELECT items FROM costs220),'price components and immutable rate references remain unchanged');
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000220101' AND status='successful' AND exceptional_receipt),1::bigint,'one separate real-money exceptional receipt persists without wrapper rollback');
SELECT is((SELECT amount FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000220101' AND exceptional_receipt),33.01::numeric,'retained receipt records actual collected amount rather than expected amount');
SELECT ok((SELECT provider='paymongo' AND method='gcash_online' AND metadata->>'provider_payment_id'='pay_wrong220' AND metadata->>'provider_event_id'='evt_wrong220' AND metadata->>'checkout_session_id'='cs_colored220v7' AND metadata->>'origin_attempt_id'=(SELECT id::text FROM payment220) AND paid_at IS NOT NULL AND metadata->>'livemode'='false' FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000220101' AND exceptional_receipt),'provider identity, signed event, original session/attempt, amount, timestamp and mode retained');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_colored220v7','pay_wrong220',3301,now(),'evt_repeat220',false)$$,'same provider payment remains idempotent');
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_colored220v7','pay_wrong220',3302,now(),'evt_conflict220',false)$$,'55000','SwiftPress provider identity conflicts with its receipt','same provider payment cannot be repriced');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE metadata->>'provider_payment_id'='pay_wrong220'),1::bigint,'repeat does not duplicate successful evidence');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000220011","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT is((public.get_mr08_payment_state('00000000-0000-4000-8000-000000220101')->>'collection_blocked')::boolean,true,'customer sees further collection blocked');
SELECT is((public.get_mr08_payment_state('00000000-0000-4000-8000-000000220101')->>'paid_centavos')::bigint,0::bigint,'exceptional money is not credited as legitimate settlement');
SELECT is((public.get_mr08_payment_state('00000000-0000-4000-8000-000000220101')->>'excess_centavos')::bigint,3301::bigint,'customer sees exact retained exceptional amount');
SELECT throws_ok($$SELECT public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000220101')$$,'55000',NULL,'further checkout blocked while discrepancy is unresolved');
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT id FROM payment220),'cs_colored220v7','pay_forged220',3301,now(),'evt_forged220',false)$$,'42501',NULL,'browser cannot manufacture exceptional provider evidence');
RESET ROLE;
SELECT * FROM finish(); ROLLBACK;
