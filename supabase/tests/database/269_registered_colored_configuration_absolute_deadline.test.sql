-- A new absolute-deadline boundary for the two Registered configuration policies.
-- Existing creation/deadline triggers stay active; no created_at UPDATE or clock override.
BEGIN;
SET LOCAL SESSION AUTHORIZATION postgres;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(3);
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

INSERT INTO public.order_submissions(id, branch_id, customer_id, service_code, order_type, status, paper_size, colored_paper_stock, quantity, subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at,created_at)
VALUES
  ('00000000-0000-0000-0000-000000730101', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'bw_print', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now(),clock_timestamp()-interval '24 hours'+interval '20 seconds'),
  ('00000000-0000-0000-0000-000000730102', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1, 0, 0, 0, 0, now(),clock_timestamp()-interval '24 hours'+interval '20 seconds'),
  ('00000000-0000-0000-0000-000000730103', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'book_binding', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now(),clock_timestamp()-interval '24 hours'+interval '20 seconds');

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
SELECT '00000000-0000-0000-0000-000000730301', seq, t.id, t.tier_code, t.display_name, true, 7, 0, NULL,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,1) AS g(seq) WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_quarter';
INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000000730302', seq, t.id, t.tier_code, t.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,1) AS g(seq) WHERE t.service_code = 'colored_print' AND t.tier_code = 'colored_minimum';


RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims='{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}';
SELECT lives_ok($$SELECT public.set_registered_customer_colored_print_configuration('00000000-0000-0000-0000-000000730102','a4','c2s_glossy_150',1,'lamination',NULL,'[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":1}]')$$,'eligible Lamination succeeds before absolute deadline');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
SELECT pg_sleep(greatest(0,extract(epoch FROM (SELECT expires_at FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000730102')-clock_timestamp()))+0.05);
SELECT ok((SELECT expires_at<=clock_timestamp() FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000730102'),'natural absolute deadline has elapsed');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims='{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}';
SELECT throws_ok($$SELECT public.set_registered_customer_colored_print_configuration('00000000-0000-0000-0000-000000730102','a4','c2s_glossy_150',1,'lamination',NULL,'[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":1}]')$$,'22023',NULL::text,'expired analysis rows cannot satisfy Lamination target');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
SELECT * FROM finish();
ROLLBACK;
