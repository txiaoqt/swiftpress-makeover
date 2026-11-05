-- New narrow-policy regression. Requires supabase_admin installer connection and full canonical baseline.
-- Setup and every assertion roll back; request sessions are authenticator, never postgres.
BEGIN;
SET LOCAL SESSION AUTHORIZATION postgres;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(22);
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
  ('00000000-0000-0000-0000-000000730201', '00000000-0000-0000-0000-000000730101', 1, 'registered', 'bw-073.pdf', 'application/pdf', 'pdf', 1024, repeat('b', 64), repeat('b', 64), 'order-files', 'test/073/bw.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000000730202', '00000000-0000-0000-0000-000000730102', 1, 'registered', 'colored-073.pdf', 'application/pdf', 'pdf', 1024, repeat('c', 64), repeat('c', 64), 'order-files', 'test/073/colored.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000000730203', '00000000-0000-0000-0000-000000730103', 1, 'registered', 'book-073.pdf', 'application/pdf', 'pdf', 1024, repeat('d', 64), repeat('d', 64), 'order-files', 'test/073/book.pdf', 3, 'valid');

INSERT INTO public.file_analyses(id, file_id, service_code, status, engine_version, total_pages, summary, started_at, completed_at)
VALUES
  ('00000000-0000-0000-0000-000000730301', '00000000-0000-0000-0000-000000730201', 'bw_print', 'completed', 'afa-test-v8', 3, '{"algorithm_version":"bw-printable-visual-v8"}', now(), now()),
  ('00000000-0000-0000-0000-000000730302', '00000000-0000-0000-0000-000000730202', 'colored_print', 'completed', 'colored-printable-color-v5', 3, '{"algorithm_version":"colored-printable-color-v5"}', now(), now()),
  ('00000000-0000-0000-0000-000000730303', '00000000-0000-0000-0000-000000730203', 'book_binding', 'completed', 'book-test-073', 3, '{}', now(), now());

INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000000730301', seq, t.id, t.tier_code, t.display_name, true, 7, 0, NULL,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,3) AS g(seq) WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_quarter';
INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000000730302', seq, t.id, t.tier_code, t.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,3) AS g(seq) WHERE t.service_code = 'colored_print' AND t.tier_code = 'colored_minimum';

INSERT INTO public.branches(id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000007322001', 'Print Closure Branch 732', 'Closure Address 732', true);

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
  ('00000000-0000-0000-0000-000007322011', 'authenticated', 'authenticated', 'closure-732732@example.invalid', '', now(), '{}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000007322012', 'authenticated', 'authenticated', 'other-732732@example.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000007322011', 'Closure Customer 732', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000007322012', 'Other Customer 732', 'customer', NULL, true);

INSERT INTO public.order_submissions(id, branch_id, customer_id, service_code, order_type, status, paper_size, colored_paper_stock, quantity, subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at)
VALUES
  ('00000000-0000-0000-0000-000007322101', '00000000-0000-0000-0000-000007322001', '00000000-0000-0000-0000-000007322011', 'bw_print', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000007322102', '00000000-0000-0000-0000-000007322001', '00000000-0000-0000-0000-000007322011', 'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000007322103', '00000000-0000-0000-0000-000007322001', '00000000-0000-0000-0000-000007322011', 'book_binding', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now());

INSERT INTO public.order_files(id, submission_id, file_sequence, storage_scope, original_file_name, mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket, original_object_path, page_count, validation_status)
VALUES
  ('00000000-0000-0000-0000-000007322201', '00000000-0000-0000-0000-000007322101', 1, 'registered', 'bw-732.pdf', 'application/pdf', 'pdf', 1024, repeat('b', 64), repeat('b', 64), 'order-files', 'test/732/bw.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000007322202', '00000000-0000-0000-0000-000007322102', 1, 'registered', 'colored-732.pdf', 'application/pdf', 'pdf', 1024, repeat('c', 64), repeat('c', 64), 'order-files', 'test/732/colored.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000007322203', '00000000-0000-0000-0000-000007322103', 1, 'registered', 'book-732.pdf', 'application/pdf', 'pdf', 1024, repeat('d', 64), repeat('d', 64), 'order-files', 'test/732/book.pdf', 3, 'valid');

INSERT INTO public.file_analyses(id, file_id, service_code, status, engine_version, total_pages, summary, started_at, completed_at)
VALUES
  ('00000000-0000-0000-0000-000007322301', '00000000-0000-0000-0000-000007322201', 'bw_print', 'completed', 'afa-test-v8', 3, '{"algorithm_version":"bw-printable-visual-v8"}', now(), now()),
  ('00000000-0000-0000-0000-000007322302', '00000000-0000-0000-0000-000007322202', 'colored_print', 'completed', 'colored-printable-color-v5', 3, '{"algorithm_version":"colored-printable-color-v5"}', now(), now()),
  ('00000000-0000-0000-0000-000007322303', '00000000-0000-0000-0000-000007322203', 'book_binding', 'completed', 'book-test-732', 3, '{}', now(), now());

INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000007322301', seq, t.id, t.tier_code, t.display_name, true, 7, 0, NULL,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,3) AS g(seq) WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_quarter';
INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-0000-0000-000007322302', seq, t.id, t.tier_code, t.display_name, true, 0, 4.50, 4.50,
  '{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR","pricing_family":"colored","commercial_coverage_pct":4.50,"colored_coverage_pct":4.50,"colored_pricing_coverage_pct":4.50,"color_detection_state":"DETECTED","is_blank":false,"visual_surcharge_tier":null,"logo_state":"NOT_DETECTED","visual_only":false}'::jsonb
FROM public.coverage_tiers t CROSS JOIN generate_series(1,3) AS g(seq) WHERE t.service_code = 'colored_print' AND t.tier_code = 'colored_minimum';

SET LOCAL request.jwt.claims='{"role":"service_role"}';
UPDATE public.file_page_analyses SET tier_code_snapshot='colored_blank',tier_name_snapshot='Blank',coverage_tier_id=(SELECT id FROM public.coverage_tiers WHERE service_code='colored_print' AND tier_code='colored_blank'),has_graphic=false,black_coverage_pct=0,colored_coverage_pct=0,colored_pricing_coverage_pct=0,analysis_payload='{"algorithm_version":"colored-printable-color-v5","page_classification":"BLANK","pricing_family":"blank","is_blank":true,"colored_coverage_pct":0,"colored_pricing_coverage_pct":0}' WHERE file_analysis_id='00000000-0000-0000-0000-000000730302' AND page_number=2;
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT is(session_user::text,'authenticator','customer request SESSION_USER is authenticator');
SELECT is(current_user::text,'authenticated','customer request CURRENT_USER is authenticated');
SELECT lives_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','own Registered Colored printable Lamination saves successfully');
SELECT is(public.get_registered_customer_colored_print_configuration('00000000-0000-0000-0000-000000730102')->'finishing_items','[{"finishing_code":"lamination","quantity":2,"target_file_id":"00000000-0000-0000-0000-000000730202","target_page_number":1}]'::jsonb,'exact Lamination target and copy quantity are retained');
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":2,"quantity":2}]''::jsonb)','22023',NULL::text,'blank page cannot be laminated');
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":99,"quantity":2}]''::jsonb)','22023',NULL::text,'nonexistent page cannot be laminated');
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730201","page_number":1,"quantity":2}]''::jsonb)','22023',NULL::text,'B&W analysis cannot satisfy Colored target');
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000732202","page_number":1,"quantity":2}]''::jsonb)','22023',NULL::text,'foreign customer file cannot satisfy own Lamination target');
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000732102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000732202","page_number":1,"quantity":2}]''::jsonb)','P0002',NULL::text,'Customer A cannot configure Customer B submission');
SELECT throws_ok('SELECT public.get_registered_customer_file_analysis_results(''00000000-0000-0000-0000-000000732102'')','P0002',NULL::text,'Customer A cannot read Customer B analysis');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730012"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','P0002',NULL::text,'Customer B cannot configure Customer A submission');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE anon; SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','42501',NULL::text,'anonymous request cannot invoke configuration');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','42501',NULL::text,'authenticated request without identity fails closed');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
SAVEPOINT inactive; UPDATE public.profiles SET is_active=false WHERE id='00000000-0000-0000-0000-000000730011';
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','42501',NULL::text,'inactive customer fails closed');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
ROLLBACK TO inactive; RELEASE SAVEPOINT inactive;
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
SAVEPOINT expired; UPDATE public.order_submissions SET status='expired' WHERE id='00000000-0000-0000-0000-000000730102';
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','P0002',NULL::text,'expired draft cannot configure');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
ROLLBACK TO expired; RELEASE SAVEPOINT expired;
SAVEPOINT invalid_file; SET LOCAL request.jwt.claims='{"role":"service_role"}'; UPDATE public.order_files SET validation_status='invalid' WHERE id='00000000-0000-0000-0000-000000730202';
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','55000',NULL::text,'invalid file fails integrity before configuration');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
ROLLBACK TO invalid_file; RELEASE SAVEPOINT invalid_file;
SAVEPOINT deleted_file;
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT public.request_registered_customer_active_order_cancellation('00000000-0000-0000-0000-000000730102');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','P0002',NULL::text,'logically canceled/deleted file cannot configure');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
ROLLBACK TO deleted_file; RELEASE SAVEPOINT deleted_file;
SAVEPOINT locked; UPDATE public.order_submissions SET configuration_locked_at=now() WHERE id='00000000-0000-0000-0000-000000730102';
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000730011"}',true);
SELECT throws_ok('SELECT public.set_registered_customer_colored_print_configuration(''00000000-0000-0000-0000-000000730102'',''a4'',''c2s_glossy_150'',2,''lamination'',NULL,''[{"file_id":"00000000-0000-0000-0000-000000730202","page_number":1,"quantity":2}]''::jsonb)','P0002',NULL::text,'locked draft cannot configure');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;
ROLLBACK TO locked; RELEASE SAVEPOINT locked;
SELECT ok(NOT has_table_privilege('swiftpress_customer_configuration_owner','public.file_analyses','SELECT') AND NOT has_table_privilege('swiftpress_customer_configuration_owner','public.file_page_analyses','SELECT'),'no broad configuration-owner SELECT added');
SELECT ok(NOT has_column_privilege('authenticated','public.file_page_analyses','analysis_payload','SELECT') AND NOT has_column_privilege('anon','public.file_page_analyses','analysis_payload','SELECT'),'no browser analysis payload SELECT added');
SELECT is((SELECT count(*) FROM pg_policy WHERE polname IN ('file_analyses_registered_colored_configuration_select','file_page_analyses_registered_colored_configuration_select') AND polcmd='r' AND polroles=ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]),2::bigint,'exactly two owner-only SELECT policies');
SELECT ok(NOT (SELECT maintenance_enabled OR deletion_enabled FROM swiftpress_file_retention.control),'File Cleaner remains disabled');
SELECT * FROM finish();
ROLLBACK;
