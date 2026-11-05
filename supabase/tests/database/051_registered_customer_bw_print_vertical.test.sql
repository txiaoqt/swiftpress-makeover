BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(68);

SELECT is((SELECT count(*) FROM public.coverage_tiers WHERE service_code='bw_print' AND is_active),12::bigint,'B&W has the cumulative v8 base, analysis, visual surcharge, logo, and blank tiers');
SELECT is((SELECT minimum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'),0.00::numeric,'Minimum begins at 0.00');
SELECT is((SELECT maximum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_minimum'),25.00::numeric,'Minimum ends at 25.00');
SELECT is((SELECT minimum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_quarter'),25.01::numeric,'Quarter begins at 25.01');
SELECT is((SELECT maximum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_quarter'),50.00::numeric,'Quarter ends at 50.00');
SELECT is((SELECT minimum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_half'),50.01::numeric,'Half begins at 50.01');
SELECT is((SELECT maximum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_half'),75.00::numeric,'Half ends at 75.00');
SELECT is((SELECT minimum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_whole'),75.01::numeric,'Whole begins at 75.01');
SELECT is((SELECT maximum_coverage_pct FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_whole'),100.00::numeric,'Whole ends at 100.00');

SELECT results_eq(
  $$SELECT tier_record.tier_code,rate_record.amount FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL AND rate_record.is_active ORDER BY tier_record.tier_code$$,
  $$VALUES ('bw_blank',0.00::numeric),('bw_half',4.00::numeric),('bw_logo',2.00::numeric),('bw_minimum',1.50::numeric),('bw_quarter',3.00::numeric),('bw_visual_high',2.00::numeric),('bw_visual_low',1.00::numeric),('bw_visual_medium',2.00::numeric),('bw_visual_quarter',1.00::numeric),('bw_visual_whole',3.00::numeric),('bw_whole',5.00::numeric)$$,
  'B&W active database rates match the approved configuration'
);
SELECT is((SELECT count(*) FROM public.document_print_rates WHERE service_code='bw_print' AND is_active AND paper_size IS NOT NULL),0::bigint,'B&W rates remain paper-size independent');
SELECT results_eq(
  $$SELECT r.finishing_code,r.amount FROM public.finishing_rates r JOIN public.finishing_options f ON f.code=r.finishing_code WHERE r.is_active AND f.is_active ORDER BY r.finishing_code$$,
  $$VALUES ('brown_envelope_long',5.00::numeric),('brown_envelope_short',4.00::numeric),('expanding_envelope_long',5.00::numeric),('expanding_envelope_short',4.00::numeric),('folder_long',7.00::numeric),('folder_short',6.00::numeric),('lamination',30.00::numeric),('staple',0.00::numeric)$$,
  'standard finishing rates match the approved configuration'
);

SELECT has_function('public','get_registered_customer_bw_print_configuration',ARRAY['uuid'],'B&W configuration read exists');
SELECT has_function('public','set_registered_customer_bw_print_configuration',ARRAY['uuid','paper_size','integer','text','integer','jsonb'],'B&W configuration mutation exists');
SELECT has_function('public','get_registered_customer_bw_print_analysis_results',ARRAY['uuid'],'B&W safe analysis projection exists');
SELECT has_function('public','calculate_registered_customer_bw_print_cost',ARRAY['uuid'],'B&W authoritative ACC exists');
SELECT has_function('public','get_registered_customer_bw_print_cost_preview',ARRAY['uuid'],'B&W trusted cost preview exists');
SELECT has_function('public','proceed_registered_customer_bw_print_submission',ARRAY['uuid'],'B&W immutable Proceed exists');
SELECT has_function('public','get_branch_bw_print_queue',ARRAY[]::text[],'branch B&W queue read exists');
SELECT has_function('public','start_next_bw_print_order',ARRAY['uuid'],'B&W Processing transition exists');
SELECT has_function('public','mark_bw_print_order_ready',ARRAY['uuid'],'B&W Ready transition exists');
SELECT has_function('public','release_bw_print_order',ARRAY['uuid','text','verification_method'],'B&W release exists');

SELECT is((SELECT rolname FROM pg_roles JOIN pg_proc ON pg_proc.proowner=pg_roles.oid WHERE pg_proc.oid='public.get_registered_customer_bw_print_configuration(uuid)'::regprocedure),'swiftpress_customer_configuration_owner','configuration read has the dedicated configuration owner');
SELECT is((SELECT rolname FROM pg_roles JOIN pg_proc ON pg_proc.proowner=pg_roles.oid WHERE pg_proc.oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'swiftpress_registered_order_owner','ACC has the isolated Registered-order owner');
SELECT is((SELECT rolname FROM pg_roles JOIN pg_proc ON pg_proc.proowner=pg_roles.oid WHERE pg_proc.oid='public.release_bw_print_order(uuid,text,public.verification_method)'::regprocedure),'swiftpress_registered_order_owner','release has the isolated Registered-order owner');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN (
  'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
  'public.get_registered_customer_payment_state(uuid)'::regprocedure,
  'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
  'public.swiftpress_order_duration_seconds(uuid)'::regprocedure,
  'public.get_registered_customer_order_detail(uuid)'::regprocedure
) AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner'),5::bigint,'all generalized protected functions retain the isolated Registered-order owner');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN (
  'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
  'public.get_registered_customer_payment_state(uuid)'::regprocedure,
  'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
  'public.swiftpress_order_duration_seconds(uuid)'::regprocedure,
  'public.get_registered_customer_order_detail(uuid)'::regprocedure
) AND prosecdef),5::bigint,'all generalized protected functions remain SECURITY DEFINER');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN (
  'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
  'public.get_registered_customer_payment_state(uuid)'::regprocedure,
  'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
  'public.swiftpress_order_duration_seconds(uuid)'::regprocedure,
  'public.get_registered_customer_order_detail(uuid)'::regprocedure
) AND 'search_path=pg_catalog'=ANY(COALESCE(proconfig,ARRAY[]::text[]))),5::bigint,'all generalized protected functions retain the safe search path');
SELECT ok((SELECT prorettype='jsonb'::regtype AND provolatile='v' FROM pg_proc WHERE oid='public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure)
  AND (SELECT prorettype='jsonb'::regtype AND provolatile='s' FROM pg_proc WHERE oid='public.get_registered_customer_payment_state(uuid)'::regprocedure)
  AND (SELECT prorettype='jsonb'::regtype AND provolatile='v' FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure)
  AND (SELECT prorettype='integer'::regtype AND provolatile='s' FROM pg_proc WHERE oid='public.swiftpress_order_duration_seconds(uuid)'::regprocedure)
  AND (SELECT prorettype='jsonb'::regtype AND provolatile='s' FROM pg_proc WHERE oid='public.get_registered_customer_order_detail(uuid)'::regprocedure),'generalized functions preserve their return types and volatility');
SELECT ok(NOT EXISTS(
  SELECT 1
  FROM pg_proc AS function_record
  CROSS JOIN LATERAL pg_catalog.aclexplode(
    COALESCE(function_record.proacl, pg_catalog.acldefault('f', function_record.proowner))
  ) AS privilege_record
  WHERE function_record.oid IN (
    'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
    'public.get_registered_customer_payment_state(uuid)'::regprocedure,
    'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
    'public.swiftpress_order_duration_seconds(uuid)'::regprocedure,
    'public.get_registered_customer_order_detail(uuid)'::regprocedure
  )
    AND privilege_record.grantee = 0
    AND privilege_record.privilege_type = 'EXECUTE'
),'PUBLIC receives no execution authority on generalized protected functions');
SELECT ok(has_function_privilege('authenticated','public.get_or_create_registered_customer_paymongo_payment(uuid)','EXECUTE')
  AND has_function_privilege('authenticated','public.get_registered_customer_payment_state(uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE')
  AND has_function_privilege('service_role','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.get_or_create_registered_customer_paymongo_payment(uuid)','EXECUTE'),'payment initiation/read and webhook finalization retain their separate trusted execution boundaries');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls FROM pg_roles WHERE rolname='swiftpress_registered_order_owner'),'Registered-order owner retains all restricted role attributes');
SELECT ok(
  NOT EXISTS(
    SELECT 1
    FROM pg_auth_members
    WHERE (
      roleid = 'swiftpress_registered_order_owner'::regrole
      OR member = 'swiftpress_registered_order_owner'::regrole
    )
      AND (
        inherit_option
        OR set_option
      )
  ),
  'Registered-order owner retains no unsafe inherited or settable role membership'
);
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'temporary Registered-order owner schema CREATE is revoked');
SELECT ok(
  EXISTS(
    SELECT 1
    FROM public.services
    WHERE code='bw_print'
      AND is_active
      AND allows_registered_orders
  ),
  'B&W remains an active Registered-Customer service for its protected payment flow'
);
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'ACC is SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),'search_path=pg_catalog','ACC has safe search_path');
SELECT ok(NOT EXISTS(
  SELECT 1
  FROM pg_proc AS function_record
  CROSS JOIN LATERAL pg_catalog.aclexplode(
    COALESCE(function_record.proacl, pg_catalog.acldefault('f', function_record.proowner))
  ) AS privilege_record
  WHERE function_record.oid = 'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure
    AND privilege_record.grantee = 0
    AND privilege_record.privilege_type = 'EXECUTE'
),'PUBLIC cannot execute B&W ACC');
SELECT ok(NOT has_function_privilege('anon','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE'),'anon cannot execute B&W ACC');
SELECT ok(has_function_privilege('authenticated','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE'),'authenticated may invoke protected B&W ACC');
SELECT ok(NOT has_function_privilege('service_role','public.release_bw_print_order(uuid,text,public.verification_method)','EXECUTE'),'service_role cannot invoke branch release');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.submission_finishing_items'::regclass),'finishing selections use RLS');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='submission_finishing_items' AND policyname='submission_finishing_items_bw_configuration_owner_all'),'B&W configuration finishing policy exists');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='file_page_analyses' AND policyname='file_page_analyses_bw_registered_order_owner_customer_select'),'B&W page-result owner policy exists');
SELECT ok(NOT has_table_privilege('authenticated','public.submission_finishing_items','INSERT'),'browser has no direct finishing INSERT');
SELECT ok(NOT has_table_privilege('authenticated','public.submission_cost_items','INSERT'),'browser has no direct cost-item INSERT');

SELECT results_eq(
  $$SELECT baseline_code,maximum_duration_seconds FROM public.etc_baselines WHERE is_active AND baseline_code IN ('bw_print_per_page','bw_print_setup') ORDER BY baseline_code$$,
  $$VALUES ('bw_print_per_page',6),('bw_print_setup',60)$$,
  'B&W ETC uses V5 configured 6-second pages and 60-second setup'
);
SELECT results_eq(
  $$SELECT baseline_code,maximum_duration_seconds FROM public.etc_baselines WHERE is_active AND baseline_code IN ('finishing_folder','finishing_lamination','finishing_staple') ORDER BY baseline_code$$,
  $$VALUES ('finishing_folder',30),('finishing_lamination',180),('finishing_staple',30)$$,
  'finishing ETC configuration is present'
);
SELECT is((SELECT count(*) FROM public.inventory_usage_rules WHERE service_code='bw_print' AND is_active),11::bigint,'B&W retains three paper, legacy toner and Lamination rules plus six physical finishing variants');
SELECT is((SELECT count(*) FROM public.inventory_usage_rules WHERE service_code='bw_print' AND finishing_code='folder'),0::bigint,'Folder has no inventory rule');
SELECT is((SELECT formula_parameters->>'coverage_divisor_pct' FROM public.inventory_usage_rules AS usage_record JOIN public.inventory_items AS item_record ON item_record.id=usage_record.inventory_item_id WHERE usage_record.service_code='bw_print' AND item_record.code='black_toner_yield' AND usage_record.is_active),'5','toner rule records the approved 5-percent yield divisor');
SELECT is((SELECT base_unit::text FROM public.inventory_items WHERE code='black_toner_yield'),'page_yield_unit','toner uses normalized page-yield units');

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'exactly 43 public application tables remain');
SELECT throws_ok($$SELECT public.calculate_registered_customer_bw_print_cost(NULL)$$,'42501',NULL,'unauthenticated B&W ACC fails closed');
SELECT throws_ok($$SELECT public.get_branch_bw_print_queue()$$,'42501',NULL,'unassigned caller cannot read the branch B&W queue');

INSERT INTO public.branches (id,name,address,is_active)
VALUES ('00000000-0000-0000-0000-000000510001','B&W Vertical Branch 051','Vertical Address 051',true);

INSERT INTO auth.users (
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  '00000000-0000-0000-0000-000000510011','authenticated','authenticated',
  'bw-customer-051@example.invalid','',now(),'{}','{}',now(),now()
);

INSERT INTO public.profiles (id,full_name,role,branch_id,is_active)
VALUES ('00000000-0000-0000-0000-000000510011','B&W Customer 051','customer',NULL,true);

INSERT INTO public.order_submissions (
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000510101',
  '00000000-0000-0000-0000-000000510001',
  '00000000-0000-0000-0000-000000510011',
  'bw_print','registered','draft','a4',2,0,0,0,0,now()
);

INSERT INTO public.order_submissions (
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000510102',
  '00000000-0000-0000-0000-000000510001',
  '00000000-0000-0000-0000-000000510011',
  'bw_print','registered','draft','a4',1,0,0,0,0,now()
);

INSERT INTO public.order_files (
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,
  page_count,validation_status
) VALUES (
  '00000000-0000-0000-0000-000000510201',
  '00000000-0000-0000-0000-000000510101',1,'registered','bw-vertical-051.pdf',
  'application/pdf','pdf',4096,repeat('b',64),repeat('b',64),'order-files','test/051/private.pdf',4,'valid'
);

INSERT INTO public.file_analyses (
  id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at
) VALUES (
  '00000000-0000-0000-0000-000000510301',
  '00000000-0000-0000-0000-000000510201','bw_print','completed','bw-test-051',4,
  '{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,
  tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload
)
SELECT '00000000-0000-0000-0000-000000510301',configured.page_number,
  tier_record.id,tier_record.tier_code,tier_record.display_name,configured.has_graphic,
  configured.black_coverage,0,configured.payload
FROM (VALUES
  (1,'bw_half',false,60.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":60,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'bw_half',true,60.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":60,"visual_content_state":"DETECTED","visual_content_union_pct":70,"visual_surcharge_tier":"WHOLE_VISUAL","visual_only":false,"logo_coverage_pct":1,"logo_state":"DETECTED"}'::jsonb),
  (3,'bw_whole',true,90.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":90,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":100,"visual_surcharge_tier":null,"visual_only":true,"logo_coverage_pct":1,"logo_state":"DETECTED"}'::jsonb),
  (4,'bw_quarter',true,40.00::numeric,
    '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":40,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) AS configured(page_number,tier_code,has_graphic,black_coverage,payload)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code='bw_print' AND tier_record.tier_code=configured.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000510011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_bw_print_configuration(
    '00000000-0000-0000-0000-000000510101','a4',2,'staple',NULL,'[]'::jsonb
  )$$,
  'eligible customer can save B&W paper, copies, and finishing configuration'
);
SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000510101')$$,
  'eligible customer can invoke authoritative B&W ACC'
);
SELECT is(
  (public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->>'total_amount')::numeric,
  42.00::numeric,
  'v8 base, mixed-page visual surcharge, logo, copies, and free Staple produce the exact trusted total'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.jsonb_array_elements(public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->'cost_items') AS item(value) WHERE item.value->'metadata'->>'component'='base'),
  4::bigint,
  'v8 ACC gives every nonblank page its ordinary base item'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.jsonb_array_elements(public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->'cost_items') AS item(value) WHERE item.value->'metadata'->>'component'='visual_content'),
  1::bigint,
  'only the mixed qualifying page receives a visual surcharge'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.jsonb_array_elements(public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->'cost_items') AS item(value) WHERE item.value->'metadata'->>'component'='logo'),
  1::bigint,
  'only the mixed confidently detected logo page receives an independent logo charge'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.jsonb_array_elements(public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->'cost_items') AS item(value) WHERE item.value->>'description' LIKE '%Page 4%'),
  1::bigint,
  'UNCERTAIN visual and logo states create no extra customer charge'
);
SELECT is(
  (SELECT (item.value->>'line_amount')::numeric FROM pg_catalog.jsonb_array_elements(public.get_registered_customer_bw_print_cost_preview('00000000-0000-0000-0000-000000510101')->'cost_items') AS item(value) WHERE item.value->>'item_type'='staple'),
  0.00::numeric,
  'Staple remains represented and free in authoritative costing'
);
SELECT lives_ok(
  $$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000510101')$$,
  'Proceed accepts and locks the recalculated B&W configuration'
);
SELECT is(
  (public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000510101')->>'amount')::numeric,
  42.00::numeric,
  'B&W payment initiation uses the exact database-authoritative locked total'
);
SELECT is(
  public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000510101')->>'payment_id',
  public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000510101')->>'payment_id',
  'repeated B&W payment initiation reuses the same pending payment'
);
SELECT throws_ok(
  $$SELECT public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000510102')$$,
  '55000','SwiftPress submission is not eligible for payment',
  'a B&W draft that has not Proceeded cannot use the protected Registered-Customer payment path'
);
SELECT throws_ok(
  $$SELECT public.set_registered_customer_bw_print_configuration(
    '00000000-0000-0000-0000-000000510101','short',1,'none',NULL,'[]'::jsonb
  )$$,
  'P0002',NULL,
  'locked B&W configuration cannot be changed after Proceed'
);

SELECT * FROM finish();
ROLLBACK;
