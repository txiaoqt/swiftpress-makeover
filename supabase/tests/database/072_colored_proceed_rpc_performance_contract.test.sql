BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(19);

SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure
  ) LIKE '%v_cost_preview :=%calculate_registered_customer_colored_print_cost%'
  AND pg_catalog.pg_get_functiondef(
    'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure
  ) NOT LIKE '%swiftpress_colored_submission_production_counts%',
  'Proceed captures the authoritative cost result without a redundant production-count call'
);

SELECT ok(
  (SELECT pg_catalog.pg_get_userbyid(proowner) = 'swiftpress_registered_order_owner'
          AND prosecdef
          AND provolatile = 'v'
          AND COALESCE(proconfig, '{}'::text[]) @>
              ARRAY['search_path=pg_catalog', 'statement_timeout=60s']::text[]
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure),
  'Proceed retains owner, volatility, SECURITY DEFINER, search path, and timeout'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.proceed_registered_customer_colored_print_submission(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.proceed_registered_customer_colored_print_submission(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.proceed_registered_customer_colored_print_submission(uuid)',
    'EXECUTE'
  ),
  'Proceed preserves authenticated-only execution exposure'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000720001', 'Colored Proceed Branch 072', 'Colored Address 072', true);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
  (
    '00000000-0000-0000-0000-000000720011', 'authenticated', 'authenticated',
    'colored-proceed-072@example.invalid', '', now(), '{}', '{}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000720012', 'authenticated', 'authenticated',
    'other-colored-072@example.invalid', '', now(), '{}', '{}', now(), now()
  );

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active) VALUES
  ('00000000-0000-0000-0000-000000720011', 'Colored Proceed Customer 072', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000720012', 'Other Colored Customer 072', 'customer', NULL, true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, colored_paper_stock, quantity,
  subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000720101',
  '00000000-0000-0000-0000-000000720001',
  '00000000-0000-0000-0000-000000720011',
  'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1,
  0, 0, 0, 0, now()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name, mime_type,
  extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
) VALUES (
  '00000000-0000-0000-0000-000000720201',
  '00000000-0000-0000-0000-000000720101', 1, 'registered',
  'colored-proceed-072.pdf', 'application/pdf', 'pdf', 4096,
  repeat('c', 64), repeat('c', 64), 'order-files', 'test/072/one-page.pdf', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages, summary,
  started_at, completed_at
) VALUES (
  '00000000-0000-0000-0000-000000720301',
  '00000000-0000-0000-0000-000000720201', 'colored_print', 'completed',
  'colored-printable-color-v5', 1,
  '{"algorithm_version":"colored-printable-color-v5"}'::jsonb, now(), now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot,
  tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct,
  colored_pricing_coverage_pct, analysis_payload
)
SELECT
  '00000000-0000-0000-0000-000000720301', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'colored_print'
  AND tier_record.tier_code = 'colored_minimum';

CREATE TEMP TABLE proceed_results_072 (
  invocation integer PRIMARY KEY,
  result jsonb NOT NULL
);
GRANT SELECT, INSERT ON proceed_results_072 TO authenticated;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000720011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_colored_print_configuration(
    '00000000-0000-0000-0000-000000720101', 'a4', 'c2s_glossy_150',
    1, 'none', NULL, '[]'::jsonb
  )$$,
  'customer configuration is accepted before Proceed'
);

SELECT lives_ok(
  $$INSERT INTO proceed_results_072 (invocation, result)
    SELECT 1, public.proceed_registered_customer_colored_print_submission(
      '00000000-0000-0000-0000-000000720101'
    )$$,
  'real authenticated Colored Proceed succeeds'
);

RESET ROLE;

SELECT ok(
  (SELECT result->>'status' = 'payment_pending'
          AND (result->>'is_locked')::boolean
          AND (result->>'total_amount')::numeric = 5.00
          AND (result->>'printable_pages')::integer = 1
   FROM proceed_results_072
   WHERE invocation = 1),
  'Proceed returns a valid locked PHP 5.00 preview'
);

SELECT ok(
  (SELECT status = 'payment_pending'
          AND configuration_locked_at IS NOT NULL
          AND total_amount = 5.00
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000720101'),
  'Proceed atomically persists payment_pending and the configuration lock'
);

SELECT is(
  (SELECT metadata->>'colored_tier_code'
   FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000720101'),
  'colored_minimum',
  'ACTUAL_COLOR 4.50 remains on the colored_minimum tier'
);

SELECT ok(
  (SELECT calculation_snapshot->>'version' = '5'
          AND calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
          AND (calculation_snapshot->>'locked_total_amount')::numeric = 5.00
          AND calculation_snapshot->>'locked_at' IS NOT NULL
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000720101'),
  'locked snapshot preserves V5 identity and the authoritative PHP 5.00 total'
);

SELECT is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000720101'),
  1::bigint,
  'first Proceed creates no duplicate cost items'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000720011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$INSERT INTO proceed_results_072 (invocation, result)
    SELECT 2, public.proceed_registered_customer_colored_print_submission(
      '00000000-0000-0000-0000-000000720101'
    )$$,
  'repeated Proceed remains idempotent'
);

RESET ROLE;

SELECT ok(
  (SELECT second.result->>'status' = 'payment_pending'
          AND (second.result->>'is_locked')::boolean
          AND (second.result->>'total_amount')::numeric = 5.00
          AND second.result->'calculation_snapshot'->>'locked_at'
              = first.result->'calculation_snapshot'->>'locked_at'
   FROM proceed_results_072 AS first
   JOIN proceed_results_072 AS second ON second.invocation = 2
   WHERE first.invocation = 1),
  'idempotent retry returns the same locked state and amount'
);

SELECT is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-0000-0000-000000720101'),
  1::bigint,
  'idempotent retry creates no duplicate cost items'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000720012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.proceed_registered_customer_colored_print_submission(
    '00000000-0000-0000-0000-000000720101'
  )$$,
  'P0002',
  'SwiftPress Colored submission is unavailable',
  'another customer cannot Proceed the protected submission'
);

RESET ROLE;

SELECT ok(
  (SELECT bool_and(relrowsecurity)
   FROM pg_catalog.pg_class
   WHERE oid IN (
     'public.order_submissions'::regclass,
     'public.order_files'::regclass,
     'public.file_analyses'::regclass,
     'public.file_page_analyses'::regclass,
     'public.submission_cost_items'::regclass
   )),
  'all directly reached protected tables retain RLS'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.order_files', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.file_analyses', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.file_page_analyses', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.submission_cost_items', 'SELECT'),
  'browser table privileges remain unbroadened'
);

SELECT ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_registered_order_owner'),
  'protected owner remains NOLOGIN, NOINHERIT, and without BYPASSRLS'
);

SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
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
  'migration preserves the non-inherited non-settable postgres administrative membership'
);

SELECT * FROM finish();
ROLLBACK;
