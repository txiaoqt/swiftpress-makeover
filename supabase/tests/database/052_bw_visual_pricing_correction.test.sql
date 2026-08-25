BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(31);

SELECT results_eq(
  $$SELECT tier_record.tier_code,rate_record.amount
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
    WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL
      AND rate_record.is_active AND tier_record.tier_code IN ('bw_visual_low','bw_visual_high')
    ORDER BY tier_record.tier_code$$,
  $$VALUES ('bw_visual_high',2.00::numeric),('bw_visual_low',1.00::numeric)$$,
  'active trusted B&W visual configuration contains the approved low and high defaults'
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
SELECT ok(pg_catalog.strpos(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),$needle$visual_content_union_pct')::numeric < 30.00$needle$)>0,'ACC validates the exact 30.00 low boundary');
SELECT ok(pg_catalog.strpos(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),$needle$visual_content_union_pct')::numeric >= 50.00$needle$)>0,'ACC applies the exact 50.00 high boundary');
SELECT ok(pg_catalog.strpos(pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),$needle$tier_code_snapshot<>'bw_visual_content'$needle$)>0,'visual-only pages retain a non-commercial analysis classification');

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
  id,file_id,service_code,status,engine_version,total_pages,started_at,completed_at
) VALUES (
  '00000000-0000-0000-0000-000000520301',
  '00000000-0000-0000-0000-000000520201','bw_print','completed','bw-printable-visual-v3',7,now(),now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,
  tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload
)
SELECT '00000000-0000-0000-0000-000000520301',configured.page_number,
  tier_record.id,tier_record.tier_code,tier_record.display_name,true,
  5.00,0,pg_catalog.jsonb_build_object(
    'is_blank',false,
    'commercial_coverage_pct',configured.commercial_pct,
    'visual_content_state',configured.visual_state,
    'visual_content_union_pct',configured.visual_pct,
    'visual_only',configured.visual_only,
    'logo_state',configured.logo_state
  )
FROM (VALUES
  (1,'bw_minimum',10.00::numeric,29.99::numeric,'NOT_DETECTED',false,'NOT_DETECTED'),
  (2,'bw_minimum',10.00::numeric,30.00::numeric,'DETECTED',false,'NOT_DETECTED'),
  (3,'bw_minimum',10.00::numeric,49.99::numeric,'DETECTED',false,'NOT_DETECTED'),
  (4,'bw_minimum',10.00::numeric,50.00::numeric,'DETECTED',false,'NOT_DETECTED'),
  (5,'bw_minimum',10.00::numeric,73.25::numeric,'DETECTED',false,'NOT_DETECTED'),
  (6,'bw_visual_content',40.00::numeric,40.00::numeric,'DETECTED',true,'NOT_DETECTED'),
  (7,'bw_minimum',10.00::numeric,75.00::numeric,'UNCERTAIN',false,'UNCERTAIN')
) AS configured(page_number,tier_code,commercial_pct,visual_pct,visual_state,visual_only,logo_state)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code='bw_print' AND tier_record.tier_code=configured.tier_code;

UPDATE public.document_print_rates AS rate_record
SET amount=1.25,updated_at=pg_catalog.clock_timestamp()
FROM public.coverage_tiers AS tier_record
WHERE rate_record.coverage_tier_id=tier_record.id AND rate_record.is_active
  AND tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_low';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000520011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000520101')$$,'approved visual boundaries produce a trusted unlocked cost');
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),16.75::numeric,'boundary fixture uses the changed active configuration rather than a hardcoded amount');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'component'='base'),6::bigint,'visual-only page receives no ordinary commercial base item');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'component'='visual_content'),5::bigint,'one combined visual item is created on each qualifying page');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier'='LOW'),3::bigint,'30.00, 49.99, and visual-only 40.00 use LOW');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier'='HIGH'),2::bigint,'50.00 and values above 50 use HIGH');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=1) AND metadata->>'component'='visual_content'),0::bigint,'29.99 receives no visual surcharge');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=2) AND metadata->>'component'='visual_content'),'LOW','exactly 30.00 receives LOW');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=3) AND metadata->>'component'='visual_content'),'LOW','49.99 receives LOW');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=4) AND metadata->>'component'='visual_content'),'HIGH','exactly 50.00 receives HIGH');
SELECT is((SELECT metadata->>'visual_tier' FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=5) AND metadata->>'component'='visual_content'),'HIGH','values above 50 receive HIGH');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=6)),1::bigint,'visual-only 40-percent page receives only its LOW visual item');
SELECT is((SELECT unit_amount FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=6)),1.25::numeric,'visual-only LOW amount comes from the trusted active rate');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE file_page_analysis_id=(SELECT id FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000520301' AND page_number=7) AND metadata->>'component' IN ('visual_content','logo')),0::bigint,'internal UNCERTAIN remains fail-closed with no visual or logo charge');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000520101')$$,'customer can lock the corrected trusted snapshot');
RESET ROLE;
SELECT ok((SELECT configuration_locked_at IS NOT NULL FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),'corrected Proceed locks the submission');

UPDATE public.document_print_rates AS rate_record
SET amount=1.50,updated_at=pg_catalog.clock_timestamp()
FROM public.coverage_tiers AS tier_record
WHERE rate_record.coverage_tier_id=tier_record.id AND rate_record.is_active
  AND tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_low';

SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000520101'),16.75::numeric,'active rate changes do not rewrite a locked total');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000520101' AND metadata->>'visual_tier'='LOW' AND unit_amount=1.25),3::bigint,'locked LOW cost-item snapshots retain their accepted unit amount');

SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000520101')$$,'P0002',NULL,'locked submission cannot be recalculated after the active rate changes');
SELECT ok((SELECT prosecdef AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),'PayMongo finalization retains its isolated SECURITY DEFINER authority');

SELECT * FROM finish();
ROLLBACK;
