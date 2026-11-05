BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(48);

SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_bw_print_analysis_results(uuid)'::regprocedure),
  'swiftpress_function_owner',
  'B&W persisted analysis read uses the narrow AFA reader owner'
);
SELECT ok((SELECT prosecdef AND provolatile = 's' FROM pg_catalog.pg_proc WHERE oid = 'public.get_registered_customer_bw_print_analysis_results(uuid)'::regprocedure), 'B&W analysis read remains STABLE SECURITY DEFINER');
SELECT ok(has_function_privilege('authenticated', 'public.get_registered_customer_bw_print_analysis_results(uuid)', 'EXECUTE'), 'authenticated may execute the B&W result read');
SELECT ok(NOT has_function_privilege('anon', 'public.get_registered_customer_bw_print_analysis_results(uuid)', 'EXECUTE'), 'anon cannot execute the B&W result read');
SELECT ok(NOT has_function_privilege('service_role', 'public.get_registered_customer_bw_print_analysis_results(uuid)', 'EXECUTE'), 'service_role cannot directly execute the B&W result read');
SELECT isnt((SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc WHERE oid = 'public.get_registered_customer_bw_print_analysis_results(uuid)'::regprocedure), 'swiftpress_registered_order_owner', 'B&W result read no longer uses the commercial owner');
SELECT ok(
  has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'page_number', 'SELECT')
  AND has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'tier_code_snapshot', 'SELECT')
  AND has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'tier_name_snapshot', 'SELECT')
  AND has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'has_graphic', 'SELECT')
  AND has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'black_coverage_pct', 'SELECT')
  AND has_column_privilege('swiftpress_function_owner', 'public.file_page_analyses', 'analysis_payload', 'SELECT'),
  'narrow reader has only the columns required for the B&W page contract'
);
SELECT ok(pg_catalog.pg_get_functiondef('public.get_registered_customer_bw_print_analysis_results(uuid)'::regprocedure) LIKE '%branch_locked_at IS NOT NULL%configuration_locked_at IS NULL%', 'B&W read retains mutable branch-locked draft eligibility');
SELECT ok(pg_catalog.pg_get_functiondef('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure) LIKE '%get_bw_print_cost_preview_engine%', 'Registered B&W preview delegates to the isolated engine');
SELECT ok(pg_catalog.pg_get_functiondef('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure) LIKE '%calculate_bw_print_cost_engine%', 'Registered B&W calculate delegates to the isolated engine');
SELECT ok(pg_catalog.pg_get_functiondef('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure) LIKE '%proceed_bw_print_submission_engine%', 'Registered B&W Proceed delegates to the isolated engine');
SELECT ok((SELECT bool_and(lower(pg_catalog.pg_get_functiondef(signature)) !~ 'from public\\.(order_submissions|order_files|file_analyses|file_page_analyses|submission_finishing_items|submission_cost_items|coverage_tiers|document_print_rates|finishing_rates)') FROM (VALUES ('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure),('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure)) AS wrapper(signature)), 'Registered B&W wrappers contain no direct commercial-table scans');
SELECT ok(pg_catalog.pg_get_functiondef('public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure) LIKE '%get_registered_customer_colored_print_cost_preview_engine%' AND lower(pg_catalog.pg_get_functiondef('public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure)) !~ 'from public\\.(order_submissions|order_files|file_analyses|file_page_analyses|submission_finishing_items|submission_cost_items|coverage_tiers|document_print_rates|finishing_rates)', 'Registered Colored preview delegates without direct commercial-table calculation; Test 174 owns isolation coverage');
SELECT ok(pg_catalog.pg_get_functiondef('public.enforce_colored_printable_output()'::regprocedure) NOT LIKE '%swiftpress_colored_submission_production_counts%', 'Colored post-cost guard consumes the locked snapshot');
SELECT ok(pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) NOT LIKE '%swiftpress_colored_submission_production_counts%' AND pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) NOT LIKE '%file_page_analyses%', 'payment confirmation no longer reconstructs Colored page counts');
SELECT ok(pg_catalog.pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure) NOT LIKE '%swiftpress_colored_submission_production_counts%' AND pg_catalog.pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure) NOT LIKE '%file_page_analyses%', 'payment creation retains its traversal-free implementation');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_function_owner') AND (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_registered_order_owner'), 'protected owners remain NOLOGIN NOINHERIT without BYPASSRLS');
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_catalog.pg_class WHERE oid IN ('public.order_submissions'::regclass, 'public.order_files'::regclass, 'public.file_analyses'::regclass, 'public.file_page_analyses'::regclass, 'public.submission_cost_items'::regclass, 'public.submission_finishing_items'::regclass, 'public.payments'::regclass, 'public.orders'::regclass)), 'RLS remains enabled on every protected hot-path table');
SELECT ok(NOT has_table_privilege('authenticated', 'public.order_files', 'SELECT') AND NOT has_table_privilege('authenticated', 'public.file_analyses', 'SELECT') AND NOT has_table_privilege('authenticated', 'public.file_page_analyses', 'SELECT') AND NOT has_table_privilege('authenticated', 'public.submission_cost_items', 'SELECT'), 'browser table privileges were not broadened');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'), 43::bigint, 'exactly 43 public application tables remain');
SELECT ok((SELECT count(*) = 1 AND bool_and(admin_option) AND NOT bool_or(inherit_option) AND NOT bool_or(set_option) FROM pg_catalog.pg_auth_members WHERE roleid = 'swiftpress_registered_order_owner'::regrole AND member = 'postgres'::regrole), 'registered-order owner administrative membership is preserved exactly');
SELECT ok((SELECT count(*) = 1 AND bool_and(admin_option) AND NOT bool_or(inherit_option) AND NOT bool_or(set_option) FROM pg_catalog.pg_auth_members WHERE roleid = 'swiftpress_function_owner'::regrole AND member = 'postgres'::regrole), 'function-owner administrative membership is preserved exactly');
SELECT is((SELECT r.amount FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id = r.coverage_tier_id WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_minimum' AND r.is_active), 1.50::numeric, 'B&W minimum base remains PHP 1.50');
SELECT is((SELECT r.amount FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id = r.coverage_tier_id WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_visual_quarter' AND r.is_active), 1.00::numeric, 'B&W quarter visual surcharge remains PHP 1.00');
SELECT is((SELECT r.amount FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id = r.coverage_tier_id WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_logo' AND r.is_active), 2.00::numeric, 'B&W mixed-page confirmed logo remains PHP 2.00');
SELECT is((SELECT r.amount FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id = r.coverage_tier_id WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_blank' AND r.is_active), 0.00::numeric, 'B&W blank remains PHP 0.00');

INSERT INTO public.branches(id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000730001', 'Print Closure Branch 073', 'Closure Address 073', true);

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
  ('00000000-0000-0000-0000-000000730011', 'authenticated', 'authenticated', 'closure-073@example.invalid', '', now(), '{}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000730012', 'authenticated', 'authenticated', 'other-073@example.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000730011', 'Closure Customer 073', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000730012', 'Other Customer 073', 'customer', NULL, true);

INSERT INTO public.order_submissions(id, branch_id, customer_id, service_code, order_type, status, paper_size, colored_paper_stock, quantity, subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at)
VALUES
  ('00000000-0000-0000-0000-000000730101', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'bw_print', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000000730102', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000000730103', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'book_binding', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now());

INSERT INTO public.order_files(id, submission_id, file_sequence, storage_scope, original_file_name, mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket, original_object_path, page_count, validation_status)
VALUES
  ('00000000-0000-0000-0000-000000730201', '00000000-0000-0000-0000-000000730101', 1, 'registered', 'bw-073.pdf', 'application/pdf', 'pdf', 1024, repeat('b', 64), repeat('b', 64), 'order-files', 'test/073/bw.pdf', 1, 'valid'),
  ('00000000-0000-0000-0000-000000730202', '00000000-0000-0000-0000-000000730102', 1, 'registered', 'colored-073.pdf', 'application/pdf', 'pdf', 1024, repeat('c', 64), repeat('c', 64), 'order-files', 'test/073/colored.pdf', 1, 'valid'),
  ('00000000-0000-0000-0000-000000730203', '00000000-0000-0000-0000-000000730103', 1, 'registered', 'book-073.pdf', 'application/pdf', 'pdf', 1024, repeat('d', 64), repeat('d', 64), 'order-files', 'test/073/book.pdf', 1, 'valid');

INSERT INTO public.file_analyses(id, file_id, service_code, status, engine_version, total_pages, summary, started_at, completed_at)
VALUES
  ('00000000-0000-0000-0000-000000730301', '00000000-0000-0000-0000-000000730201', 'bw_print', 'completed', 'afa-test-v8', 1, '{"algorithm_version":"bw-printable-visual-v8"}', now(), now()),
  ('00000000-0000-0000-0000-000000730302', '00000000-0000-0000-0000-000000730202', 'colored_print', 'completed', 'colored-printable-color-v5', 1, '{"algorithm_version":"colored-printable-color-v5"}', now(), now()),
  ('00000000-0000-0000-0000-000000730303', '00000000-0000-0000-0000-000000730203', 'book_binding', 'completed', 'book-test-073', 1, '{}', now(), now());

INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000000730301', 1, t.id, t.tier_code, t.display_name, true, 7, 0, NULL,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
FROM public.coverage_tiers t WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_quarter';
INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000000730302', 1, t.id, t.tier_code, t.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers t WHERE t.service_code = 'colored_print' AND t.tier_code = 'colored_minimum';

SELECT set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000730011","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.get_registered_customer_bw_print_analysis_results('00000000-0000-0000-0000-000000730101')$$, 'authenticated owner can read B&W persisted results');
RESET ROLE;
SELECT set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000730012","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_bw_print_analysis_results('00000000-0000-0000-0000-000000730101')$$, 'P0002', 'SwiftPress B&W analysis is unavailable', 'another customer cannot read the B&W submission');
RESET ROLE;
SELECT set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000730011","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT ok((public.get_registered_customer_bw_print_analysis_results('00000000-0000-0000-0000-000000730101')->'files'->0->'analysis'->'pages'->0) ?& ARRAY['page_number','tier_code_snapshot','tier_name_snapshot','has_graphic','black_coverage_pct','commercial_coverage_pct','visual_content_state','visual_content_union_pct','visual_only','logo_state','is_blank'], 'B&W page JSON retains the exact V8 evidence fields');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000730101')$$, 'real one-page B&W V8 cost succeeds');
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id = '00000000-0000-0000-0000-000000730101'), 6.00::numeric, 'B&W base plus visual plus logo remains PHP 6.00');
SELECT ok((SELECT calculation_snapshot->>'version' = '4' AND calculation_snapshot->>'algorithm_version' = 'bw-printable-visual-v8' AND (calculation_snapshot->'page_analyses'->0->>'black_coverage_pct')::numeric = 7 FROM public.order_submissions WHERE id = '00000000-0000-0000-0000-000000730101'), 'trusted B&W snapshot preserves V8 and physical black coverage');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id = '00000000-0000-0000-0000-000000730101'), 3::bigint, 'B&W cost writes three non-duplicate components');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000730101')$$, 'B&W Proceed succeeds');
RESET ROLE;
SELECT ok((SELECT status = 'payment_pending' AND configuration_locked_at IS NOT NULL AND (calculation_snapshot->>'locked_total_amount')::numeric = total_amount FROM public.order_submissions WHERE id = '00000000-0000-0000-0000-000000730101'), 'B&W Proceed atomically locks the calculated total');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000730101')$$, 'repeated B&W Proceed is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id = '00000000-0000-0000-0000-000000730101'), 3::bigint, 'repeated B&W Proceed creates no duplicate items');

SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_colored_print_configuration('00000000-0000-0000-0000-000000730102', 'a4', 'c2s_glossy_150', 1, 'none', NULL, '[]'::jsonb)$$, 'Colored configuration is accepted');
SELECT lives_ok($$SELECT public.calculate_registered_customer_colored_print_cost('00000000-0000-0000-0000-000000730102')$$, 'real one-page Colored V5 cost succeeds');
RESET ROLE;
SELECT ok((SELECT total_amount = 5.00 AND calculation_snapshot->>'version' = '5' AND calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5' FROM public.order_submissions WHERE id = '00000000-0000-0000-0000-000000730102') AND (SELECT metadata->>'colored_tier_code' = 'colored_minimum' FROM public.submission_cost_items WHERE submission_id = '00000000-0000-0000-0000-000000730102'), 'ACTUAL_COLOR 4.50 remains colored_minimum at PHP 5.00 with V5 snapshot');
SET LOCAL ROLE authenticated;
SELECT ok((public.get_registered_customer_colored_print_cost_preview('00000000-0000-0000-0000-000000730102')->>'printable_pages')::integer = 1 AND (public.get_registered_customer_colored_print_cost_preview('00000000-0000-0000-0000-000000730102')->>'blank_pages')::integer = 0, 'Colored preview returns trusted snapshot counts');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-0000-0000-000000730102')$$, 'Colored Proceed accepts and locks the valid snapshot');
SELECT lives_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-0000-0000-000000730102')$$, 'repeated Colored Proceed remains idempotent');
RESET ROLE;
SELECT throws_ok($$UPDATE public.order_submissions SET status = status, calculation_snapshot = '{}'::jsonb WHERE id = '00000000-0000-0000-0000-000000730102'$$, '55000', 'SwiftPress Colored production snapshot is invalid', 'malformed locked snapshot is rejected');
SELECT throws_ok($$UPDATE public.order_submissions SET status = status, calculation_snapshot = calculation_snapshot || '{"version":4}'::jsonb WHERE id = '00000000-0000-0000-0000-000000730102'$$, '55000', 'SwiftPress Colored production snapshot is invalid', 'wrong-version locked snapshot is rejected');
SELECT throws_ok($$UPDATE public.order_submissions SET status = status, calculation_snapshot = jsonb_set(calculation_snapshot, '{printable_pages_per_copy}', '0') WHERE id = '00000000-0000-0000-0000-000000730102'$$, '55000', 'SwiftPress Colored production snapshot is inconsistent', 'zero-printable locked snapshot is rejected');
SELECT throws_ok($$UPDATE public.order_submissions SET status = status, calculation_snapshot = jsonb_set(calculation_snapshot, '{actual_color_pages_per_copy}', '2') WHERE id = '00000000-0000-0000-0000-000000730102'$$, '55000', 'SwiftPress Colored production snapshot is inconsistent', 'mismatched locked count identities are rejected');

SELECT set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000730011","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000730103')$$, 'Book Binding shared persisted result reader still works');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
