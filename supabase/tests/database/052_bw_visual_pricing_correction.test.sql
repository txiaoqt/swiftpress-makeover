BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(31);

SELECT results_eq(
  $$SELECT tier_record.tier_code,rate_record.amount
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
    WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL
      AND rate_record.is_active AND tier_record.tier_code IN ('bw_visual_quarter','bw_visual_medium','bw_visual_whole')
    ORDER BY tier_record.tier_code$$,
  $$VALUES ('bw_visual_medium',2.00::numeric),('bw_visual_quarter',1.00::numeric),('bw_visual_whole',3.00::numeric)$$,
  'active trusted B&W v8 visual configuration contains the approved surcharge defaults'
);
SELECT is(
  (
    SELECT count(*)
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE tier_record.service_code = 'bw_print'
      AND tier_record.tier_code = 'bw_visual_content'
      AND rate_record.is_active
  ),
  0::bigint,
  'the superseded single visual monetary rate is never active'
);
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'consolidated B&W contract creates no 41st table');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'swiftpress_registered_order_owner','final ACC retains the isolated owner');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'final ACC remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'search_path=pg_catalog','final ACC retains the safe search path');
SELECT ok(NOT EXISTS(
  SELECT 1
  FROM pg_proc AS function_record
  CROSS JOIN LATERAL pg_catalog.aclexplode(
    COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))
  ) AS privilege_record
  WHERE function_record.oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure
    AND privilege_record.grantee=0
    AND privilege_record.privilege_type='EXECUTE'
),'PUBLIC cannot execute final ACC');
SELECT ok(has_function_privilege('authenticated','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE'),'authenticated retains protected ACC execution');
SELECT ok(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure) LIKE '%8.57%13.29%19.95%','ACC validates the exact v8 visual boundaries');
SELECT ok(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure) LIKE '%QUARTER_VISUAL%MEDIUM_VISUAL%WHOLE_VISUAL%','ACC applies the three exact v8 surcharge tiers');
SELECT ok(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure) NOT LIKE '%tier_code_snapshot <> ''bw_visual_content''%','visual-only pages now retain their ordinary base classification');

INSERT INTO public.branches (id,name,address,is_active)
VALUES ('00000000-0000-0000-0000-000000520001','B&W Correction Branch 052','Correction Address 052',true);

INSERT INTO auth.users (
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  '00000000-0000-0000-0000-000000520011','authenticated','authenticated',
  'bw-customer-052@example.invalid','',now(),'{}','{}',now(),now()
);

INSERT INTO public.profiles (id,full_name,role,branch_id,is_active)
VALUES ('00000000-0000-0000-0000-000000520011','B&W Customer 052','customer',NULL,true);

INSERT INTO public.order_submissions (
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000520101',
  '00000000-0000-0000-0000-000000520001',
  '00000000-0000-0000-0000-000000520011',
  'bw_print','registered','draft','a4',1,0,0,0,0,now()
);

INSERT INTO public.order_files (
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,
  page_count,validation_status
) VALUES (
  '00000000-0000-0000-0000-000000520201',
  '00000000-0000-0000-0000-000000520101',1,'registered','synthetic-visual-boundaries.pdf',
  'application/pdf','pdf',4096,repeat('c',64),repeat('c',64),'order-files','test/052/synthetic.pdf',7,'valid'
);

INSERT INTO public.file_analyses (
  id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at
) VALUES (
  '00000000-0000-0000-0000-000000520301',
  '00000000-0000-0000-0000-000000520201','bw_print','completed','bw-printable-visual-v8',7,
  '{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,
  tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload
)
SELECT '00000000-0000-0000-0000-000000520301',configured.page_number,
  tier_record.id,tier_record.tier_code,tier_record.display_name,true,
  5.00,0,pg_catalog.jsonb_build_object(
    'is_blank',false,
    'algorithm_version','bw-printable-visual-v8',
    'commercial_coverage_pct',configured.commercial_pct,
    'visual_content_state',configured.visual_state,
    'visual_content_union_pct',configured.visual_pct,
    'visual_surcharge_tier',configured.visual_tier,
    'visual_only',configured.visual_only,
    'logo_coverage_pct',0,
    'logo_state',configured.logo_state
  )
FROM (VALUES
  (1,'bw_minimum',10.00::numeric,8.57::numeric,'NOT_DETECTED',NULL::text,false,'NOT_DETECTED'),
  (2,'bw_minimum',10.00::numeric,8.58::numeric,'DETECTED','QUARTER_VISUAL',false,'NOT_DETECTED'),
  (3,'bw_minimum',10.00::numeric,13.29::numeric,'DETECTED','QUARTER_VISUAL',false,'NOT_DETECTED'),
  (4,'bw_minimum',10.00::numeric,13.30::numeric,'DETECTED','MEDIUM_VISUAL',false,'NOT_DETECTED'),
  (5,'bw_minimum',10.00::numeric,19.96::numeric,'DETECTED','WHOLE_VISUAL',false,'NOT_DETECTED'),
  (6,'bw_quarter',40.00::numeric,40.00::numeric,'NOT_DETECTED',NULL::text,true,'NOT_DETECTED'),
  (7,'bw_minimum',10.00::numeric,0.00::numeric,'NOT_DETECTED',NULL::text,false,'NOT_DETECTED')
) AS configured(page_number,tier_code,commercial_pct,visual_pct,visual_state,visual_tier,visual_only,logo_state)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code='bw_print' AND tier_record.tier_code=configured.tier_code;

UPDATE public.document_print_rates AS rate_record
SET amount=1.25,updated_at=pg_catalog.clock_timestamp()
FROM public.coverage_tiers AS tier_record
WHERE rate_record.coverage_tier_id=tier_record.id AND rate_record.is_active
  AND tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_quarter';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000520011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000520101')$$,'approved visual boundaries produce a trusted unlocked cost');
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),19.50::numeric,'v8 boundary fixture uses the changed active Quarter Visual configuration');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'component'='base'),7::bigint,'every nonblank page receives an ordinary base item');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'component'='visual_content'),4::bigint,'one visual item is created on each qualifying mixed page');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier'='QUARTER_VISUAL'),2::bigint,'8.58 and 13.29 use Quarter Visual');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier' IN ('MEDIUM_VISUAL','WHOLE_VISUAL')),2::bigint,'13.30 and 19.96 use the higher v8 tiers');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=1) AND metadata->>'component'='visual_content'),0::bigint,'8.57 receives no visual surcharge');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=2) AND metadata->>'component'='visual_content'),'QUARTER_VISUAL','exactly 8.58 receives Quarter Visual');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=3) AND metadata->>'component'='visual_content'),'QUARTER_VISUAL','exactly 13.29 remains Quarter Visual');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=4) AND metadata->>'component'='visual_content'),'MEDIUM_VISUAL','exactly 13.30 receives Medium Visual');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=5) AND metadata->>'component'='visual_content'),'WHOLE_VISUAL','19.96 receives Whole Visual');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=6)),1::bigint,'visual-only page receives only its ordinary base item');
SELECT is((SELECT unit_amount FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=6)),3.00::numeric,'visual-only amount comes from the ordinary Quarter base rate');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=7) AND metadata->>'component' IN ('visual_content','logo')),0::bigint,'below-threshold non-detected evidence creates no visual or logo charge');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000520101')$$,'customer can lock the corrected trusted snapshot');
RESET ROLE;
SELECT ok((SELECT configuration_locked_at IS NOT NULL FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),'corrected Proceed locks the submission');

UPDATE public.document_print_rates AS rate_record
SET amount=1.50,updated_at=pg_catalog.clock_timestamp()
FROM public.coverage_tiers AS tier_record
WHERE rate_record.coverage_tier_id=tier_record.id AND rate_record.is_active
  AND tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_quarter';

SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),19.50::numeric,'active rate changes do not rewrite a locked total');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier'='QUARTER_VISUAL' AND unit_amount=1.25),2::bigint,'locked Quarter Visual cost-item snapshots retain their accepted unit amount');

SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000520101')$$,'P0002',NULL,'locked submission cannot be recalculated after the active rate changes');
SELECT ok((SELECT prosecdef AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),'PayMongo finalization retains its isolated SECURITY DEFINER authority');

SELECT * FROM finish();
ROLLBACK;
