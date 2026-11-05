BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;

SELECT plan(33);

SELECT is(
  (SELECT pg_catalog.count(*) FROM public.coverage_tiers
   WHERE service_code='bw_print'
     AND tier_code IN ('bw_visual_quarter','bw_visual_medium','bw_visual_whole')
     AND is_active),
  3::bigint,
  'B&W v8 has exactly three active visual surcharge tiers'
);

SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_quarter' AND rate_record.is_active),1.00::numeric,'Quarter Visual surcharge is PHP 1.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_medium' AND rate_record.is_active),2.00::numeric,'Medium Visual surcharge is PHP 2.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_whole' AND rate_record.is_active),3.00::numeric,'Whole Visual surcharge is PHP 3.00');

SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_low' AND rate_record.is_active),1.00::numeric,'frozen Colored compatibility LOW rate remains PHP 1.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_visual_high' AND rate_record.is_active),2.00::numeric,'frozen Colored compatibility HIGH rate remains PHP 2.00');

SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_minimum' AND rate_record.is_active),1.50::numeric,'Minimum base price remains PHP 1.50');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_quarter' AND rate_record.is_active),3.00::numeric,'Quarter base price remains PHP 3.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_half' AND rate_record.is_active),4.00::numeric,'Half base price remains PHP 4.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_whole' AND rate_record.is_active),5.00::numeric,'Whole base price remains PHP 5.00');
SELECT is((SELECT rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE tier_record.service_code='bw_print' AND tier_record.tier_code='bw_logo' AND rate_record.is_active),2.00::numeric,'confirmed mixed-page logo surcharge remains PHP 2.00');

SELECT is(
  (SELECT pg_catalog.count(*) FROM information_schema.tables
   WHERE table_schema='public' AND table_type='BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
   WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),
  'swiftpress_registered_order_owner',
  'B&W v8 ACC retains its dedicated owner'
);

SELECT ok(
  (SELECT prosecdef AND provolatile='v'
          AND COALESCE(proconfig,'{}'::text[]) @> ARRAY['search_path=pg_catalog']::text[]
   FROM pg_catalog.pg_proc
   WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),
  'B&W v8 ACC remains VOLATILE SECURITY DEFINER with safe search_path'
);

SELECT ok(
  has_function_privilege('authenticated','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND NOT EXISTS(
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))
    ) AS privilege_record
    WHERE function_record.oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure
      AND privilege_record.grantee=0
      AND privilege_record.privilege_type='EXECUTE'
  ),
  'B&W v8 ACC preserves authenticated-only application execution'
);

SELECT ok(
  pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%bw-printable-visual-v8%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%''version'',4%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    NOT LIKE '%bw-printable-visual-v7%',
  'B&W costing and snapshot contract require analyzer v8 and snapshot version 4'
);

SELECT ok(
  pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%8.57%13.29%19.95%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%QUARTER_VISUAL%MEDIUM_VISUAL%WHOLE_VISUAL%',
  'B&W v8 validates the exact two-decimal visual surcharge boundaries and tiers'
);

SELECT ok(
  pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%tier_record.tier_code IN (''bw_minimum'',''bw_quarter'',''bw_half'',''bw_whole'')%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    NOT LIKE '%tier_code_snapshot <> ''bw_visual_content''%',
  'visual-only pages use ordinary Base Price Coverage tiers'
);

SELECT ok(
  pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%visual_only''=''false''%visual_content_state''=''DETECTED''%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure)
    LIKE '%visual_only''=''false''%logo_state''=''DETECTED''%',
  'visual and logo additions are unavailable on visual-only pages'
);

SELECT ok(
  pg_catalog.pg_get_functiondef('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure)
    LIKE '%bw_visual_high%bw_visual_low%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure)
    NOT LIKE '%bw_visual_quarter%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure)
    NOT LIKE '%bw_visual_medium%'
  AND pg_catalog.pg_get_functiondef('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure)
    NOT LIKE '%bw_visual_whole%',
  'Colored V5 monochrome pricing remains on its frozen compatibility rate family'
);

INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-0000-0000-000000680001','B&W v8 Branch 068','Synthetic Address 068',true);

INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
)
VALUES(
  '00000000-0000-0000-0000-000000680011','authenticated','authenticated',
  'bw-v8-068@example.invalid','',pg_catalog.now(),'{}','{}',
  pg_catalog.now(),pg_catalog.now()
);

INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-0000-0000-000000680011','Synthetic B&W v8 Customer','customer',NULL,true);

INSERT INTO public.order_submissions(
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
)
SELECT configured.id,'00000000-0000-0000-0000-000000680001',
  '00000000-0000-0000-0000-000000680011','bw_print','registered','draft','a4',1,
  0,0,0,0,pg_catalog.now()
FROM (VALUES
  ('00000000-0000-0000-0000-000000680101'::uuid),
  ('00000000-0000-0000-0000-000000680102'::uuid),
  ('00000000-0000-0000-0000-000000680103'::uuid),
  ('00000000-0000-0000-0000-000000680104'::uuid)
) AS configured(id);

INSERT INTO public.order_files(
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,
  original_object_path,page_count,validation_status
)
SELECT configured.file_id,configured.submission_id,1,'registered',
  configured.file_name,'application/pdf','pdf',2048,configured.sha,
  configured.sha,'order-files','test/068/'||configured.file_name,1,'valid'
FROM (VALUES
  ('00000000-0000-0000-0000-000000680201'::uuid,'00000000-0000-0000-0000-000000680101'::uuid,'mixed.pdf',repeat('1',64)),
  ('00000000-0000-0000-0000-000000680202'::uuid,'00000000-0000-0000-0000-000000680102'::uuid,'visual-only.pdf',repeat('2',64)),
  ('00000000-0000-0000-0000-000000680203'::uuid,'00000000-0000-0000-0000-000000680103'::uuid,'logo-and-visual.pdf',repeat('3',64)),
  ('00000000-0000-0000-0000-000000680204'::uuid,'00000000-0000-0000-0000-000000680104'::uuid,'visual-logo.pdf',repeat('4',64))
) AS configured(file_id,submission_id,file_name,sha);

INSERT INTO public.file_analyses(
  id,file_id,service_code,status,engine_version,total_pages,summary,
  started_at,completed_at
)
SELECT configured.analysis_id,configured.file_id,'bw_print','completed',
  'afa-test-v8',1,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,
  pg_catalog.now(),pg_catalog.now()
FROM (VALUES
  ('00000000-0000-0000-0000-000000680301'::uuid,'00000000-0000-0000-0000-000000680201'::uuid),
  ('00000000-0000-0000-0000-000000680302'::uuid,'00000000-0000-0000-0000-000000680202'::uuid),
  ('00000000-0000-0000-0000-000000680303'::uuid,'00000000-0000-0000-0000-000000680203'::uuid),
  ('00000000-0000-0000-0000-000000680304'::uuid,'00000000-0000-0000-0000-000000680204'::uuid)
) AS configured(analysis_id,file_id);

INSERT INTO public.file_page_analyses(
  file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,
  tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,
  analysis_payload
)
SELECT configured.analysis_id,1,tier_record.id,tier_record.tier_code,
  tier_record.display_name,true,configured.black_coverage,0,configured.payload
FROM (VALUES
  (
    '00000000-0000-0000-0000-000000680301'::uuid,'bw_quarter',6.37::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":0,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"NOT_DETECTED"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000680302'::uuid,'bw_quarter',8.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":35,"logo_coverage_pct":0,"visual_only":true,"visual_content_state":"NOT_DETECTED","visual_surcharge_tier":null,"logo_state":"NOT_DETECTED"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000680303'::uuid,'bw_quarter',7.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000680304'::uuid,'bw_minimum',1.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":1,"visual_content_union_pct":0,"logo_coverage_pct":1,"visual_only":true,"visual_content_state":"NOT_DETECTED","visual_surcharge_tier":null,"logo_state":"DETECTED"}'::jsonb
  )
) AS configured(analysis_id,tier_code,black_coverage,payload)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code='bw_print'
 AND tier_record.tier_code=configured.tier_code;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000680011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000680101')$$,'mixed text plus ordinary visual costing succeeds');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000680102')$$,'visual-only base costing succeeds');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000680103')$$,'mixed text plus logo plus other visual costing succeeds');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000680104')$$,'visual-only logo anti-double-count costing succeeds');

RESET ROLE;

SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000680101'),4.00::numeric,'Quarter text plus Quarter Visual totals PHP 4.00');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000680102'),3.00::numeric,'visual-only Quarter uses only the PHP 3.00 base price');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000680103'),6.00::numeric,'Quarter text plus logo plus Quarter Visual totals PHP 6.00');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000680104'),1.50::numeric,'visual-only logo uses only the PHP 1.50 base price');

SELECT is((SELECT pg_catalog.count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000680101' AND metadata->>'component'='visual_content'),1::bigint,'mixed ordinary visual produces one surcharge component');
SELECT is((SELECT pg_catalog.count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000680102'),1::bigint,'visual-only page produces only one base component');
SELECT is((SELECT pg_catalog.count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000680103'),3::bigint,'mixed logo and other visual produces three non-overlapping components');
SELECT is((SELECT pg_catalog.count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000680104'),1::bigint,'visual-only logo cannot produce independent visual or logo additions');

SELECT ok(
  (SELECT calculation_snapshot->>'version'='4'
          AND calculation_snapshot->>'algorithm_version'='bw-printable-visual-v8'
   FROM public.order_submissions
   WHERE id='00000000-0000-0000-0000-000000680103'),
  'accepted B&W v8 cost preview records snapshot version 4 and analyzer v8'
);

SELECT * FROM finish();
ROLLBACK;
