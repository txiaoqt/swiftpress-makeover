BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(28);

INSERT INTO public.branches (id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000710001', 'Colored Cost Branch 071', 'Colored Address 071', true);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000710011', 'authenticated', 'authenticated',
  'colored-cost-071@example.invalid', '', now(), '{}', '{}', now(), now()
);

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES ('00000000-0000-0000-0000-000000710011', 'Colored Cost Customer 071', 'customer', NULL, true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, colored_paper_stock, quantity,
  subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at
) VALUES
  (
    '00000000-0000-0000-0000-000000710101',
    '00000000-0000-0000-0000-000000710001',
    '00000000-0000-0000-0000-000000710011',
    'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1,
    0, 0, 0, 0, now()
  ),
  (
    '00000000-0000-0000-0000-000000710102',
    '00000000-0000-0000-0000-000000710001',
    '00000000-0000-0000-0000-000000710011',
    'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 2,
    0, 0, 0, 0, now()
  );

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name, mime_type,
  extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
) VALUES
  (
    '00000000-0000-0000-0000-000000710201',
    '00000000-0000-0000-0000-000000710101', 1, 'registered',
    'colored-one-page-071.pdf', 'application/pdf', 'pdf', 4096,
    repeat('a', 64), repeat('a', 64), 'order-files', 'test/071/one-page.pdf', 1, 'valid'
  ),
  (
    '00000000-0000-0000-0000-000000710202',
    '00000000-0000-0000-0000-000000710102', 1, 'registered',
    'colored-mixed-071.pdf', 'application/pdf', 'pdf', 8192,
    repeat('b', 64), repeat('b', 64), 'order-files', 'test/071/mixed.pdf', 4, 'valid'
  );

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages, summary,
  started_at, completed_at
) VALUES
  (
    '00000000-0000-0000-0000-000000710301',
    '00000000-0000-0000-0000-000000710201', 'colored_print', 'completed',
    'colored-printable-color-v5', 1,
    '{"algorithm_version":"colored-printable-color-v5"}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000710302',
    '00000000-0000-0000-0000-000000710202', 'colored_print', 'completed',
    'colored-printable-color-v5', 4,
    '{"algorithm_version":"colored-printable-color-v5"}'::jsonb, now(), now()
  );

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot,
  tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct,
  colored_pricing_coverage_pct, analysis_payload
)
SELECT
  '00000000-0000-0000-0000-000000710301', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'colored_print'
  AND tier_record.tier_code = 'colored_minimum';

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot,
  tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct,
  colored_pricing_coverage_pct, analysis_payload
)
SELECT
  '00000000-0000-0000-0000-000000710302', configured.page_number,
  tier_record.id, tier_record.tier_code, tier_record.display_name,
  configured.has_graphic, configured.black_coverage,
  configured.colored_coverage, configured.pricing_coverage, configured.payload
FROM (VALUES
  (
    1, 'colored_blank', false, 0.00::numeric, 0.00::numeric, 0.00::numeric,
    '{"algorithm_version":"colored-printable-color-v5","page_classification":"BLANK","pricing_family":"blank","commercial_coverage_pct":0,"colored_coverage_pct":0,"colored_pricing_coverage_pct":0,"color_detection_state":"NOT_DETECTED","is_blank":true,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
  ),
  (
    2, 'bw_minimum', false, 10.00::numeric, 0.00::numeric, 0.00::numeric,
    '{"algorithm_version":"colored-printable-color-v5","page_classification":"MONOCHROME","pricing_family":"bw","commercial_coverage_pct":10,"colored_coverage_pct":0,"colored_pricing_coverage_pct":0,"color_detection_state":"NOT_DETECTED","is_blank":false,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
  ),
  (
    3, 'colored_minimum', true, 0.00::numeric, 4.50::numeric, 4.50::numeric,
    '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
  ),
  (
    4, 'colored_medium', true, 0.00::numeric, 30.00::numeric, 30.00::numeric,
    '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":30,"colored_coverage_pct":30,"colored_pricing_coverage_pct":30,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
  )
) AS configured(
  page_number, tier_code, has_graphic, black_coverage,
  colored_coverage, pricing_coverage, payload
)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.tier_code = configured.tier_code
 AND tier_record.service_code = CASE
   WHEN configured.tier_code = 'bw_minimum' THEN 'bw_print'
   ELSE 'colored_print'
 END;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000710011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_colored_print_configuration(
    '00000000-0000-0000-0000-000000710101', 'a4', 'c2s_glossy_150',
    1, 'none', NULL, '[]'::jsonb
  )$$,
  'one-page customer configuration is accepted'
);

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_colored_print_cost(
    '00000000-0000-0000-0000-000000710101'
  )$$,
  'real authenticated one-page Colored cost RPC succeeds'
);

RESET ROLE;

SELECT is(
  (public.get_registered_customer_colored_print_cost_preview(
    '00000000-0000-0000-0000-000000710101'
  )->>'total_amount')::numeric,
  5.00::numeric,
  'one ACTUAL_COLOR page at 4.50 percent costs exactly PHP 5.00'
);

SELECT is(
  (public.get_registered_customer_colored_print_cost_preview(
    '00000000-0000-0000-0000-000000710101'
  )->>'subtotal_amount')::numeric,
  5.00::numeric,
  'one-page subtotal remains exactly PHP 5.00'
);

SELECT is(
  (public.get_registered_customer_colored_print_cost_preview(
    '00000000-0000-0000-0000-000000710101'
  )->>'finishing_amount')::numeric,
  0.00::numeric,
  'one-page fixture has no finishing charge'
);

SELECT is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000710101'),
  1::bigint,
  'one-page fixture writes exactly one authoritative cost item'
);

SELECT is(
  (SELECT metadata->>'colored_tier_code' FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000710101'),
  'colored_minimum',
  '4.50 percent maps to the frozen colored_minimum tier'
);

SELECT ok(
  (SELECT calculation_snapshot->>'version' = '5'
          AND calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710101'),
  'snapshot retains version 5 and the frozen Colored analyzer contract'
);

SELECT ok(
  (SELECT calculation_snapshot->>'paper_size' = 'a4'
          AND calculation_snapshot->>'paper_stock' = 'c2s_glossy_150'
          AND calculation_snapshot->>'copies' = '1'
          AND calculation_snapshot->>'source_pages_per_copy' = '1'
          AND calculation_snapshot->>'printable_pages_per_copy' = '1'
          AND calculation_snapshot->>'blank_pages_skipped_per_copy' = '0'
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710101'),
  'one-page snapshot preserves canonical stock, copies, and production counts'
);

SELECT ok(
  (SELECT calculation_snapshot->'files'->0->>'canonical_sha256_hex' = repeat('a', 64)
          AND calculation_snapshot->'page_analyses'->0->'analysis_payload'->>'page_classification' = 'ACTUAL_COLOR'
          AND calculation_snapshot->'page_analyses'->0->>'colored_pricing_coverage_pct' = '4.50'
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710101'),
  'one-page snapshot preserves canonical identity and exact stored V5 evidence'
);

SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_colored_print_configuration(
    '00000000-0000-0000-0000-000000710102', 'a4', 'c2s_glossy_150',
    2, 'staple', NULL, '[]'::jsonb
  )$$,
  'mixed fixture accepts copies greater than one with finishing'
);

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_colored_print_cost(
    '00000000-0000-0000-0000-000000710102'
  )$$,
  'real authenticated mixed-page Colored cost RPC succeeds'
);

RESET ROLE;

SELECT ok(
  (SELECT total_pages = 4
          AND calculation_snapshot->>'printable_pages_per_copy' = '3'
          AND calculation_snapshot->>'blank_pages_skipped_per_copy' = '1'
          AND calculation_snapshot->>'monochrome_pages_per_copy' = '1'
          AND calculation_snapshot->>'actual_color_pages_per_copy' = '2'
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710102'),
  'mixed output preserves Blank, Monochrome, and Actual Color production counts'
);

SELECT is(
  (SELECT quantity FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710102'),
  2,
  'mixed output preserves copies greater than one'
);

SELECT results_eq(
  $$SELECT page.value->'analysis_payload'->>'page_classification'
    FROM public.order_submissions AS submission_record
    CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(
      submission_record.calculation_snapshot->'page_analyses'
    ) AS page(value)
    WHERE submission_record.id = '00000000-0000-0000-0000-000000710102'
    ORDER BY (page.value->>'page_number')::integer$$,
  $$VALUES ('BLANK'), ('MONOCHROME'), ('ACTUAL_COLOR'), ('ACTUAL_COLOR')$$,
  'mixed snapshot preserves all page classifications in source order'
);

SELECT results_eq(
  $$SELECT cost_record.metadata->>'pricing_family'
    FROM public.submission_cost_items AS cost_record
    JOIN public.file_page_analyses AS page_record
      ON page_record.id = cost_record.file_page_analysis_id
    WHERE cost_record.submission_id = '00000000-0000-0000-0000-000000710102'
      AND cost_record.item_type = 'document_page'
    ORDER BY page_record.page_number$$,
  $$VALUES ('blank'), ('bw'), ('colored'), ('colored')$$,
  'mixed authoritative items preserve blank, B&W, and Colored pricing families'
);

SELECT results_eq(
  $$SELECT COALESCE(
      cost_record.metadata->>'colored_tier_code',
      cost_record.metadata->>'bw_tier_code'
    )
    FROM public.submission_cost_items AS cost_record
    JOIN public.file_page_analyses AS page_record
      ON page_record.id = cost_record.file_page_analysis_id
    WHERE cost_record.submission_id = '00000000-0000-0000-0000-000000710102'
      AND cost_record.item_type = 'document_page'
    ORDER BY page_record.page_number$$,
  $$VALUES ('colored_blank'), ('bw_minimum'), ('colored_minimum'), ('colored_medium')$$,
  'mixed authoritative items preserve frozen tier mapping'
);

SELECT is(
  (SELECT subtotal_amount FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710102'),
  33.00::numeric,
  'mixed subtotal preserves tier prices multiplied by two copies'
);

SELECT is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000710102'
     AND item_type = 'staple'),
  1::bigint,
  'mixed costing preserves the selected finishing item'
);

SELECT ok(
  (SELECT subtotal_amount = (calculation_snapshot->>'subtotal_amount')::numeric
          AND finishing_amount = (calculation_snapshot->>'finishing_amount')::numeric
          AND total_amount = (calculation_snapshot->>'total_amount')::numeric
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000710102'),
  'stored totals remain identical to the authoritative snapshot totals'
);

SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_colored_print_cost(
    '00000000-0000-0000-0000-000000710102'
  )$$,
  'recalculation remains safe and deterministic'
);

RESET ROLE;

SELECT is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000710102'),
  5::bigint,
  'recalculation replaces rather than duplicates authoritative cost items'
);

SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
   WHERE oid = 'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
  'swiftpress_registered_order_owner',
  'optimized RPC retains its isolated owner'
);

SELECT ok(
  (SELECT prosecdef FROM pg_catalog.pg_proc
   WHERE oid = 'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
  'optimized RPC remains SECURITY DEFINER'
);

SELECT ok(
  (SELECT COALESCE(proconfig, '{}'::text[]) @>
          ARRAY['search_path=pg_catalog', 'statement_timeout=60s']::text[]
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
  'optimized RPC retains safe search_path and the 60-second statement timeout'
);

SELECT ok(
  has_function_privilege('authenticated', 'public.calculate_registered_customer_colored_print_cost(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.calculate_registered_customer_colored_print_cost(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('service_role', 'public.calculate_registered_customer_colored_print_cost(uuid)', 'EXECUTE'),
  'optimized RPC preserves authenticated-only execution exposure'
);

SELECT ok(
  (SELECT bool_and(relrowsecurity)
   FROM pg_catalog.pg_class
   WHERE oid IN (
     'public.order_submissions'::regclass,
     'public.order_files'::regclass,
     'public.file_analyses'::regclass,
     'public.file_page_analyses'::regclass,
     'public.submission_cost_items'::regclass,
     'public.submission_finishing_items'::regclass
   ))
  AND (SELECT count(*) FROM information_schema.tables
       WHERE table_schema = 'public' AND table_type = 'BASE TABLE') = 43,
  'RLS remains enabled and exactly 43 public application tables remain'
);

SELECT ok(
  (
    SELECT count(*) = 1
      AND bool_and(admin_option)
      AND NOT bool_or(inherit_option)
      AND NOT bool_or(set_option)
    FROM pg_catalog.pg_auth_members
    WHERE roleid = 'swiftpress_registered_order_owner'::regrole
      AND member = 'postgres'::regrole
  ),
  'migration preserves the exact non-inherited non-settable postgres administrative membership'
);

SELECT * FROM finish();
ROLLBACK;
