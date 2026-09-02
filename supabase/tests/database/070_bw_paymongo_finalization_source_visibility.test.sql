BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(30);

CREATE TEMP TABLE expected_policies_070 (policyname text PRIMARY KEY);
INSERT INTO expected_policies_070 (policyname) VALUES
  ('order_submissions_bw_reg_owner_payment_gateway_select'),
  ('order_files_bw_reg_owner_payment_gateway_select'),
  ('file_analyses_bw_reg_owner_payment_gateway_select'),
  ('file_page_analyses_bw_reg_owner_payment_gateway_select');

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'),
  4::bigint,
  'the four dedicated B&W payment-finalization source policies exist'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.roles = ARRAY['swiftpress_registered_order_owner']::name[]),
  4::bigint,
  'all four policies target only the isolated Registered-order owner'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.cmd = 'SELECT'),
  4::bigint,
  'all four policies are SELECT-only'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.qual LIKE '%swiftpress_is_service_role_request()%'),
  4::bigint,
  'all four policies require the trusted service-role request predicate'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.qual LIKE '%service_code%bw_print%'),
  4::bigint,
  'all four policies are restricted to B&W source records'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.qual LIKE '%order_type%registered%'
     AND policy_record.qual LIKE '%guest_session_id%IS NULL%'),
  4::bigint,
  'all four policies are restricted to registered non-guest submissions'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   JOIN expected_policies_070 USING (policyname)
   WHERE policy_record.schemaname = 'public'
     AND policy_record.qual LIKE '%status%payment_pending%'
     AND policy_record.qual LIKE '%configuration_locked_at%IS NOT NULL%'),
  4::bigint,
  'all four policies require a locked payment-pending submission'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies AS policy_record
   WHERE policy_record.schemaname = 'public'
     AND policy_record.policyname LIKE '%bw_reg_owner_payment_gateway%'
     AND policy_record.cmd IN ('INSERT', 'UPDATE', 'DELETE', 'ALL')),
  0::bigint,
  'the migration adds no B&W payment-gateway mutation policy'
);

SELECT ok(
  NOT has_table_privilege('service_role', 'public.order_submissions', 'SELECT')
  AND NOT has_table_privilege('service_role', 'public.order_files', 'SELECT')
  AND NOT has_table_privilege('service_role', 'public.file_analyses', 'SELECT')
  AND NOT has_table_privilege('service_role', 'public.file_page_analyses', 'SELECT'),
  'service_role receives no direct SELECT grant on protected B&W source tables'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.order_submissions', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.order_files', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.file_analyses', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.file_page_analyses', 'SELECT'),
  'authenticated browser sessions receive no direct protected-source SELECT grant'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.order_submissions', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.order_files', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.file_analyses', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.file_page_analyses', 'SELECT'),
  'anon receives no direct protected-source SELECT grant'
);

SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'the correction creates no 41st public application table'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000700001', 'B&W Finalizer Branch 070', 'Finalizer Address 070', true);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000700011', 'authenticated', 'authenticated',
  'bw-finalizer-070@example.invalid', '', now(), '{}', '{}', now(), now()
);

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES ('00000000-0000-0000-0000-000000700011', 'B&W Finalizer Customer 070', 'customer', NULL, true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status, paper_size, quantity,
  subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000700101',
  '00000000-0000-0000-0000-000000700001',
  '00000000-0000-0000-0000-000000700011',
  'bw_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0, now()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name, mime_type,
  extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket,
  original_object_path, page_count, validation_status
) VALUES (
  '00000000-0000-0000-0000-000000700201',
  '00000000-0000-0000-0000-000000700101', 1, 'registered', 'bw-finalizer-070.pdf',
  'application/pdf', 'pdf', 4096, repeat('7', 64), repeat('7', 64),
  'order-files', 'test/070/private.pdf', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages, summary,
  started_at, completed_at
) VALUES (
  '00000000-0000-0000-0000-000000700301',
  '00000000-0000-0000-0000-000000700201', 'bw_print', 'completed', 'afa-test-v8', 1,
  '{"algorithm_version":"bw-printable-visual-v8"}'::jsonb, now(), now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot,
  tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct,
  analysis_payload
)
SELECT
  '00000000-0000-0000-0000-000000700301', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, false, 10.00, 0,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'bw_print'
  AND tier_record.tier_code = 'bw_minimum';

SELECT is(
  (SELECT count(*) FROM public.file_analyses AS analysis_record
   JOIN public.file_page_analyses AS page_record
     ON page_record.file_analysis_id = analysis_record.id
   WHERE analysis_record.id = '00000000-0000-0000-0000-000000700301'
     AND analysis_record.status = 'completed'
     AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
     AND page_record.analysis_payload->>'algorithm_version' = 'bw-printable-visual-v8'
     AND (page_record.analysis_payload->>'is_blank')::boolean = false),
  1::bigint,
  'fixture contains one printable page under the canonical B&W v8 contract'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000700011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_bw_print_configuration(
    '00000000-0000-0000-0000-000000700101', 'a4', 1, 'none', NULL, '[]'::jsonb
  )$$,
  'customer saves the canonical B&W configuration'
);

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost(
    '00000000-0000-0000-0000-000000700101'
  )$$,
  'customer creates the authoritative B&W pricing snapshot'
);

SELECT lives_ok(
  $$SELECT public.proceed_registered_customer_bw_print_submission(
    '00000000-0000-0000-0000-000000700101'
  )$$,
  'customer locks and proceeds the B&W submission to payment'
);

CREATE TEMP TABLE payment_070 (id uuid, checkout_id text, amount_cents bigint);
GRANT SELECT, INSERT, UPDATE ON payment_070 TO authenticated;
GRANT SELECT ON payment_070 TO service_role;

INSERT INTO payment_070 (id, checkout_id)
SELECT
  (payment_result->>'payment_id')::uuid,
  'cs_bwfinalizer070'
FROM (
  SELECT public.get_or_create_registered_customer_paymongo_payment(
    '00000000-0000-0000-0000-000000700101'
  ) AS payment_result
) AS created_payment;

SELECT lives_ok(
  $$SELECT public.attach_registered_customer_paymongo_checkout(
    (SELECT id FROM payment_070),
    'cs_bwfinalizer070',
    'https://checkout.paymongo.com/cs_bwfinalizer070'
  )$$,
  'customer attaches the pending GCash PayMongo checkout reference'
);

RESET ROLE;

UPDATE payment_070 AS fixture_payment
SET amount_cents = pg_catalog.round(payment_record.amount * 100)::bigint
FROM public.payments AS payment_record
WHERE payment_record.id = fixture_payment.id;

SELECT is(
  (SELECT calculation_snapshot->>'version' FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000700101'),
  '4',
  'Proceed locks the current B&W pricing snapshot version 4'
);

SELECT ok(
  (SELECT status = 'payment_pending'
          AND configuration_locked_at IS NOT NULL
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000700101')
  AND (SELECT status = 'pending'
              AND method = 'gcash_online'
              AND provider = 'paymongo'
              AND provider_reference = 'cs_bwfinalizer070'
       FROM public.payments
       WHERE id = (SELECT id FROM payment_070)),
  'fixture reaches the locked B&W payment-pending state with a pending PayMongo GCash checkout'
);

SET ROLE postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);

SELECT is(
  (SELECT count(*) FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000700101')
  + (SELECT count(*) FROM public.order_files
     WHERE id = '00000000-0000-0000-0000-000000700201')
  + (SELECT count(*) FROM public.file_analyses
     WHERE id = '00000000-0000-0000-0000-000000700301')
  + (SELECT count(*) FROM public.file_page_analyses
     WHERE file_analysis_id = '00000000-0000-0000-0000-000000700301'),
  0::bigint,
  'the protected owner cannot use gateway-only source visibility outside service-role request context'
);

SET ROLE postgres;
REVOKE swiftpress_registered_order_owner FROM postgres;
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;

SELECT lives_ok(
  $$SELECT public.confirm_registered_customer_paymongo_payment(
    (SELECT id FROM payment_070), 'cs_bwfinalizer070', 'pay_bwfinalizer070',
    (SELECT amount_cents FROM payment_070), now(), 'evt_bw_finalizer_070', false
  )$$,
  'service-role finalizer can read locked B&W v8 source rows through the order-insert trigger'
);

RESET ROLE;

CREATE TEMP TABLE order_070 AS
SELECT id FROM public.orders
WHERE submission_id = '00000000-0000-0000-0000-000000700101';
GRANT SELECT ON order_070 TO service_role;

SELECT is(
  (SELECT status FROM public.payments WHERE id = (SELECT id FROM payment_070)),
  'successful'::public.payment_status,
  'finalizer marks the trusted PayMongo payment successful'
);

SELECT is((SELECT count(*) FROM order_070), 1::bigint, 'finalizer creates exactly one order');

SELECT is(
  (SELECT status FROM public.orders WHERE id = (SELECT id FROM order_070)),
  'confirmed'::public.order_status,
  'finalizer creates the order in confirmed state'
);

SELECT is(
  (SELECT count(*) FROM public.order_files
   WHERE id = '00000000-0000-0000-0000-000000700201'
     AND order_id = (SELECT id FROM order_070)),
  1::bigint,
  'finalizer attaches the canonical source file to the confirmed order'
);

SELECT is(
  (SELECT status FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000700101'),
  'converted'::public.submission_status,
  'finalizer converts the completed submission'
);

SELECT is(
  (SELECT count(*) FROM public.queue_entries
   WHERE order_id = (SELECT id FROM order_070) AND removed_at IS NULL),
  1::bigint,
  'finalizer creates exactly one active production queue entry'
);

SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;

SELECT lives_ok(
  $$SELECT public.confirm_registered_customer_paymongo_payment(
    (SELECT id FROM payment_070), 'cs_bwfinalizer070', 'pay_bwfinalizer070',
    (SELECT amount_cents FROM payment_070), now(), 'evt_bw_finalizer_070', false
  )$$,
  'repeated provider delivery remains idempotent'
);

RESET ROLE;

SELECT is(
  (SELECT count(*) FROM public.orders
   WHERE submission_id = '00000000-0000-0000-0000-000000700101'),
  1::bigint,
  'idempotent finalization creates no duplicate order'
);

SELECT is(
  (SELECT count(*) FROM public.queue_entries
   WHERE order_id = (SELECT id FROM order_070) AND removed_at IS NULL),
  1::bigint,
  'idempotent finalization creates no duplicate active queue entry'
);

SELECT * FROM finish();
ROLLBACK;
