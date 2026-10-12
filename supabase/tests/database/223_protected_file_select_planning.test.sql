-- Current protected reads retain independent original predicates and statement snapshots.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions; SET LOCAL search_path=extensions,public,pg_catalog; SET LOCAL statement_timeout='3s'; SET LOCAL lock_timeout='500ms'; SELECT no_plan();

CREATE TEMP TABLE expected_223(table_name text,original_predicate text);
INSERT INTO expected_223 VALUES
('order_files','(EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = ''book_binding''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.branch_locked_at IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('order_files','(EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = ''bw_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('order_files','(public.swiftpress_is_service_role_request() AND (storage_scope = ''registered''::public.storage_scope) AND (deleted_at IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = ''bw_print''::text) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = ''payment_pending''::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL)))))'),
('order_files','((storage_scope = ''registered''::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.service_code = ''bw_print''::text) AND (public.current_user_role() = ''customer''::public.user_role)))))'),
('order_files','(public.swiftpress_is_service_role_request() AND (deleted_at IS NULL) AND (validation_status = ''valid''::public.file_validation_status) AND (canonical_sha256_hex IS NOT NULL) AND (page_count > 0) AND ((storage_scope = ''registered''::public.storage_scope) OR ((storage_scope = ''walk_in_temporary''::public.storage_scope) AND (order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (public.order_submissions submission_record
     JOIN public.orders order_record ON (((order_record.id = order_files.order_id) AND (order_record.submission_id = submission_record.id))))
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.order_type = ''walk_in''::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (submission_record.service_code = ANY (ARRAY[''bw_print''::text, ''colored_print''::text, ''book_binding''::text])) AND (order_record.order_type = ''walk_in''::public.order_type) AND (order_record.customer_id IS NULL) AND (order_record.guest_session_id = submission_record.guest_session_id) AND (order_record.branch_id = submission_record.branch_id) AND (order_record.service_code = submission_record.service_code) AND (order_record.status = ANY (ARRAY[''confirmed''::public.order_status, ''processing''::public.order_status, ''ready_for_claiming''::public.order_status, ''completed''::public.order_status])) AND (order_record.queue_lane = ''standard''::public.queue_lane) AND (EXISTS ( SELECT 1
           FROM jsonb_array_elements((order_record.pricing_snapshot -> ''files''::text)) snapshot(value)
          WHERE (((snapshot.value ->> ''file_id''::text) = (order_files.id)::text) AND ((snapshot.value ->> ''canonical_sha256_hex''::text) = order_files.canonical_sha256_hex))))))))) AND
CASE extension
    WHEN ''pdf''::text THEN ((mime_type = ''application/pdf''::text) AND (sha256_hex = canonical_sha256_hex) AND (original_bucket IS NOT NULL) AND (original_object_path IS NOT NULL))
    WHEN ''docx''::text THEN ((mime_type = ''application/vnd.openxmlformats-officedocument.wordprocessingml.document''::text) AND (preview_bucket IS NOT NULL) AND (preview_object_path IS NOT NULL) AND (preview_generated_at IS NOT NULL))
    WHEN ''png''::text THEN ((storage_scope = ''registered''::public.storage_scope) AND (mime_type = ''image/png''::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    WHEN ''jpg''::text THEN ((storage_scope = ''registered''::public.storage_scope) AND (mime_type = ''image/jpeg''::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    WHEN ''jpeg''::text THEN ((storage_scope = ''registered''::public.storage_scope) AND (mime_type = ''image/jpeg''::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    ELSE false
END)'),
('order_files','(EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = ''colored_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('order_files','((storage_scope = ''registered''::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = ''colored_print''::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = ''customer''::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())))))'),
('order_files','((order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.orders order_record
  WHERE ((order_record.id = order_files.order_id) AND (order_record.customer_id = public.current_profile_id()) AND (order_record.order_type = ''registered''::public.order_type) AND (public.current_user_role() = ''customer''::public.user_role)))))'),
('order_files','(public.swiftpress_is_service_role_request() AND (storage_scope = ''registered''::public.storage_scope))'),
('order_files','((storage_scope = ''walk_in_temporary''::public.storage_scope) AND (deleted_at IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND public.swiftpress_is_service_role_request() AND (submission_record.order_type = ''walk_in''::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (submission_record.service_code = ANY (ARRAY[''book_binding''::text, ''bw_print''::text, ''colored_print''::text, ''photo_print''::text])) AND (submission_record.status = ''payment_pending''::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL)))))'),
('order_files','((order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.orders order_record
  WHERE ((order_record.id = order_files.order_id) AND public.is_branch_admin_for(order_record.branch_id)))))'),
('order_files','(EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = ''photo_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('order_files','((storage_scope = ''registered''::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = ''photo_print''::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = ''customer''::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())))))'),
('order_files','((storage_scope = ''registered''::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.service_code = ''book_binding''::text) AND (public.current_user_role() = ''customer''::public.user_role)))))'),
('order_files','((storage_scope = ''registered''::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = ''tarpaulin_printing''::text)))))'),
('file_analyses','((service_code = ''book_binding''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = ''book_binding''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))))'),
('file_analyses','((service_code = ''bw_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = ''bw_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))))'),
('file_analyses','(public.swiftpress_is_service_role_request() AND (service_code = ''bw_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = ''registered''::public.storage_scope) AND (file_record.deleted_at IS NULL) AND (submission_record.service_code = ''bw_print''::text) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = ''payment_pending''::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL)))))'),
('file_analyses','((service_code = ''bw_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.service_code = ''bw_print''::text) AND (public.current_user_role() = ''customer''::public.user_role)))))'),
('file_analyses','((service_code = ''bw_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.orders order_record ON ((order_record.id = file_record.order_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND public.can_access_branch(order_record.branch_id)))))'),
('file_analyses','((service_code = ''colored_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = ''colored_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))))'),
('file_analyses','((service_code = ''colored_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = ''customer''::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())))))'),
('file_analyses','((service_code = ''photo_print''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = ''photo_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))))'),
('file_analyses','((service_code = ''photo_print''::text) AND (public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.service_code = ''photo_print''::text) AND (public.current_user_role() = ''customer''::public.user_role))))))'),
('file_analyses','((service_code = ''book_binding''::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = ''registered''::public.storage_scope) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.service_code = ''book_binding''::text) AND (public.current_user_role() = ''customer''::public.user_role)))))'),
('file_page_analyses','(EXISTS ( SELECT 1
   FROM ((public.file_analyses a
     JOIN public.order_files f ON ((f.id = a.file_id)))
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((a.id = file_page_analyses.file_analysis_id) AND (a.service_code = ''bw_print''::text) AND (s.service_code = ''bw_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('file_page_analyses','(public.swiftpress_is_service_role_request() AND (EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = ''bw_print''::text) AND (file_record.storage_scope = ''registered''::public.storage_scope) AND (file_record.deleted_at IS NULL) AND (submission_record.service_code = ''bw_print''::text) AND (submission_record.order_type = ''registered''::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = ''payment_pending''::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL)))))'),
('file_page_analyses','(EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = ''bw_print''::text) AND (submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = ''customer''::public.user_role))))'),
('file_page_analyses','(EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.orders order_record ON ((order_record.id = file_record.order_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = ''bw_print''::text) AND public.can_access_branch(order_record.branch_id))))'),
('file_page_analyses','(EXISTS ( SELECT 1
   FROM ((public.file_analyses a
     JOIN public.order_files f ON ((f.id = a.file_id)))
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((a.id = file_page_analyses.file_analysis_id) AND (a.service_code = ''colored_print''::text) AND (s.service_code = ''colored_print''::text) AND (s.order_type = ''walk_in''::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))'),
('file_page_analyses','(EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = ''colored_print''::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = ''customer''::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request()))))');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'exactly41 application tables');
SELECT is((SELECT count(*) FROM pg_policy WHERE polname IN('order_files_coordinated_protected_select','file_analyses_coordinated_protected_select','file_page_analyses_coordinated_protected_select') AND polcmd='r' AND polpermissive AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polwithcheck IS NULL),3::bigint,'shared-join predicates preserve original private role and SELECT-only modes');
SELECT is((SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_rls_%'),0::bigint,'no snapshot-changing authorization helper remains');
SELECT ok(NOT has_table_privilege('authenticated','public.order_files','SELECT') AND NOT has_table_privilege('service_role','public.order_files','SELECT') AND NOT has_table_privilege('anon','public.order_files','SELECT'),'request roles gain no direct protected file SELECT');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'swiftpress%' AND (rolcanlogin OR rolbypassrls)),'owner remains private without CREATE or BYPASSRLS');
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

RESET ROLE;
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-0000-0000-000000223002','223 Other Branch','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid,'authenticated','authenticated','rls-'||n||'@223.invalid','',now(),'{}','{}',now(),now() FROM generate_series(223011,223012) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-0000-0000-000000223011','223 Assigned Admin','branch_admin','00000000-0000-0000-0000-000000700001',true),
('00000000-0000-0000-0000-000000223012','223 Other Admin','branch_admin','00000000-0000-0000-0000-000000223002',true);
-- Materialized synthetic rows keep negative contexts from vacuously comparing zero rows.
CREATE TEMP TABLE fixture223_order_files AS SELECT * FROM public.order_files;
CREATE TEMP TABLE fixture223_file_analyses AS SELECT * FROM public.file_analyses;
CREATE TEMP TABLE fixture223_file_page_analyses AS SELECT * FROM public.file_page_analyses;
GRANT SELECT ON expected_223,fixture223_order_files,fixture223_file_analyses,fixture223_file_page_analyses TO swiftpress_registered_order_owner;
CREATE FUNCTION pg_temp.compare223() RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $compare$
DECLARE e record; valid boolean; current_predicate text;
BEGIN
 FOR e IN SELECT table_name,string_agg('('||original_predicate||')',' OR ') original_union FROM pg_temp.expected_223 GROUP BY table_name LOOP
  SELECT pg_get_expr(polqual,polrelid) INTO current_predicate FROM pg_policy WHERE polname=e.table_name||'_coordinated_protected_select' AND polrelid=('public.'||e.table_name)::regclass;
  EXECUTE format('SELECT bool_and((%s) IS NOT DISTINCT FROM (%s)) FROM pg_temp.%I AS %I',current_predicate,e.original_union,'fixture223_'||e.table_name,e.table_name) INTO valid;
  IF valid IS DISTINCT FROM true THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END $compare$;
GRANT EXECUTE ON FUNCTION pg_temp.compare223() TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree under service-role request after canonical admission');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000700011"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree for owning active Registered Customer');
SELECT is((SELECT count(*) FROM public.file_analyses),1::bigint,'own customer retains populated analysis read');
SELECT is((SELECT count(*) FROM public.file_page_analyses),1::bigint,'own customer retains populated page read');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000223999"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree for unrelated subject');
SELECT is((SELECT count(*) FROM public.file_analyses),0::bigint,'unrelated subject analysis denied');
SELECT is((SELECT count(*) FROM public.file_page_analyses),0::bigint,'unrelated subject pages denied');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000223011"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree for assigned Branch Admin');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_admin_dashboard()->'counts'->>'active')::integer,1,'valid admitted queue fixture supplies assigned-branch Dashboard');
SELECT is((public.get_branch_admin_dashboard()->'counts'->>'confirmed')::integer,1,'Dashboard retains authoritative Confirmed count');
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;

SELECT is((SELECT count(*) FROM public.file_analyses),1::bigint,'assigned Branch Admin retains admitted-order analysis');
SELECT is((SELECT count(*) FROM public.file_page_analyses),1::bigint,'assigned Branch Admin retains admitted-order pages');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000223012"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree for other Branch Admin');
SELECT is((SELECT count(*) FROM public.file_analyses),0::bigint,'other Branch Admin analysis denied');
SELECT is((SELECT count(*) FROM public.file_page_analyses),0::bigint,'other Branch Admin pages denied');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT ok(pg_temp.compare223(),'all31 original predicate unions agree with missing subject');
SELECT is((SELECT count(*) FROM public.file_analyses),0::bigint,'missing subject analysis denied');
SELECT is((SELECT count(*) FROM public.file_page_analyses),0::bigint,'missing subject pages denied');
RESET ROLE;
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid WHERE c.relnamespace='public'::regnamespace AND NOT t.tgisinternal AND t.tgenabled='D'),'all application triggers remain enabled');
SELECT * FROM finish();
ROLLBACK;
