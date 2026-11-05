BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SET LOCAL statement_timeout = '5s';

SELECT extensions.plan(34);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
      AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
      AND NOT rolbypassrls
   FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_bw_cost_owner'),
  'B&W commercial owner retains every safe role attribute'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   ) AND proowner = 'swiftpress_bw_cost_owner'::regrole),
  3::bigint,
  'exactly the three B&W commercial engines retain the B&W owner'
);

SELECT extensions.ok(
  (SELECT bool_and(prosecdef AND proconfig @> ARRAY['search_path=pg_catalog'])
   FROM pg_catalog.pg_proc WHERE oid IN (
     'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'all B&W engines remain SECURITY DEFINER with safe search_path'
);

SELECT extensions.ok(
  (SELECT provolatile = 's' FROM pg_catalog.pg_proc WHERE oid =
    'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND (SELECT bool_and(provolatile = 'v') FROM pg_catalog.pg_proc WHERE oid IN (
    'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
  )),
  'B&W preview remains STABLE and calculate/Proceed remain VOLATILE'
);

SELECT extensions.ok(
  (SELECT bool_and(proconfig @> ARRAY['statement_timeout=60s'])
   FROM pg_catalog.pg_proc WHERE oid IN (
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'B&W calculate and Proceed retain the 60-second production timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
    ) AS a
    WHERE p.oid IN (
      'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    ) AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute B&W engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM (VALUES
      ('anon'::name), ('authenticated'::name), ('service_role'::name)
    ) AS role_record(role_name)
    CROSS JOIN (VALUES
      ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    WHERE pg_catalog.has_function_privilege(
      role_record.role_name, engine.signature, 'EXECUTE'
    )
  ),
  'anon authenticated and service_role cannot execute B&W engines'
);

SELECT extensions.ok(
  (SELECT bool_and(pg_catalog.has_function_privilege(
    'swiftpress_function_owner', signature, 'EXECUTE'))
   FROM (VALUES
     ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'Guest wrapper owner can execute every B&W engine'
);

SELECT extensions.ok(
  (SELECT bool_and(pg_catalog.has_function_privilege(
    'swiftpress_registered_order_owner', signature, 'EXECUTE'))
   FROM (VALUES
     ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'Registered wrapper owner can execute every B&W engine'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
    ) AS a
    WHERE p.oid IN (
      'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    ) AND a.privilege_type = 'EXECUTE' AND a.grantee NOT IN (
      'swiftpress_bw_cost_owner'::regrole,
      'swiftpress_function_owner'::regrole,
      'swiftpress_registered_order_owner'::regrole
    )
  ),
  'B&W engine ACL contains only its owner and two protected wrapper owners'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure,
    'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
    'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure
  ) AND proowner = 'swiftpress_registered_order_owner'::regrole),
  3::bigint,
  'Registered B&W wrappers retain the Registered order owner'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_guest_bw_print_cost_preview(uuid,text,uuid)'::regprocedure,
    'public.calculate_guest_bw_print_cost(uuid,text,uuid)'::regprocedure,
    'public.proceed_guest_bw_print_submission(uuid,text,uuid)'::regprocedure
  ) AND proowner = 'swiftpress_function_owner'::regrole),
  3::bigint,
  'Guest B&W wrappers retain the function owner'
);

SELECT extensions.ok(
  (SELECT bool_and(pg_catalog.pg_get_functiondef(signature) LIKE '%' || target || '%')
   FROM (VALUES
     ('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure, 'get_bw_print_cost_preview_engine'),
     ('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure, 'calculate_bw_print_cost_engine'),
     ('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure, 'proceed_bw_print_submission_engine')
   ) AS wrapper(signature, target)),
  'Registered B&W wrappers delegate to the matching isolated engines'
);

SELECT extensions.ok(
  (SELECT bool_and(lower(pg_catalog.pg_get_functiondef(signature)) !~
    'from public\\.(order_submissions|order_files|file_analyses|file_page_analyses|submission_finishing_items|submission_cost_items|coverage_tiers|document_print_rates|finishing_rates)')
   FROM (VALUES
     ('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure),
     ('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),
     ('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure)
   ) AS wrapper(signature)),
  'Registered B&W wrappers contain no direct commercial-table scans'
);

SELECT extensions.ok(
  (SELECT bool_and(prosrc LIKE '%validate_guest_access_token%')
   FROM pg_catalog.pg_proc WHERE oid IN (
     'public.get_guest_bw_print_cost_preview(uuid,text,uuid)'::regprocedure,
     'public.calculate_guest_bw_print_cost(uuid,text,uuid)'::regprocedure,
     'public.proceed_guest_bw_print_submission(uuid,text,uuid)'::regprocedure
   )),
  'Guest B&W wrappers retain Guest token validation'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_policy
   WHERE 'swiftpress_bw_cost_owner'::regrole = ANY(polroles)),
  9::bigint,
  'B&W owner retains exactly its established nine policies'
);

SELECT extensions.ok(
  (SELECT bool_and(lower(COALESCE(pg_catalog.pg_get_expr(polqual, polrelid), '') || ' ' ||
                         COALESCE(pg_catalog.pg_get_expr(polwithcheck, polrelid), '')) LIKE '%bw_print%')
   FROM pg_catalog.pg_policy
   WHERE 'swiftpress_bw_cost_owner'::regrole = ANY(polroles)),
  'every B&W owner policy remains service-scoped'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_policy
    WHERE 'swiftpress_bw_cost_owner'::regrole = ANY(polroles)
      AND lower(COALESCE(pg_catalog.pg_get_expr(polqual, polrelid), '') || ' ' ||
                COALESCE(pg_catalog.pg_get_expr(polwithcheck, polrelid), '')) ~
          'colored_print|book_binding|photo_print|tarpaulin_printing|current_profile_id|current_user_role|can_access_branch|swiftpress_is_service_role_request'
  ),
  'B&W policies contain no unrelated service or authorization-helper expansion'
);

SELECT extensions.ok(
  NOT pg_catalog.has_table_privilege('anon', 'public.file_analyses', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('authenticated', 'public.file_page_analyses', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('service_role', 'public.submission_cost_items', 'INSERT'),
  'B&W isolation adds no browser or API raw-table grants'
);

SELECT extensions.ok(
  (SELECT NOT rolbypassrls FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_bw_cost_owner'),
  'B&W owner has no BYPASSRLS'
);

SELECT extensions.ok(
  NOT pg_catalog.has_schema_privilege('swiftpress_bw_cost_owner', 'public', 'CREATE')
  AND NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members
    WHERE roleid = 'swiftpress_bw_cost_owner'::regrole
      AND member = 'postgres'::regrole AND set_option
  ),
  'B&W migration leaves no schema CREATE or postgres SET authority'
);

INSERT INTO public.branches(id, name, address, is_active)
VALUES ('00000000-0000-4000-8000-000000177001', 'B&W Registered Isolation 177', 'QA 177', true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000177001';

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
  ('00000000-0000-4000-8000-000000177011', 'authenticated', 'authenticated', 'owner-177@example.invalid', '', now(), '{}', '{}', now(), now()),
  ('00000000-0000-4000-8000-000000177012', 'authenticated', 'authenticated', 'other-177@example.invalid', '', now(), '{}', '{}', now(), now());

INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-4000-8000-000000177011', 'Owner 177', 'customer', NULL, true),
  ('00000000-0000-4000-8000-000000177012', 'Other 177', 'customer', NULL, true);

INSERT INTO public.order_submissions(id, branch_id, customer_id, service_code, order_type, status, paper_size, quantity, subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at)
VALUES
  ('00000000-0000-4000-8000-000000177101', '00000000-0000-4000-8000-000000177001', '00000000-0000-4000-8000-000000177011', 'bw_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0, now()),
  ('00000000-0000-4000-8000-000000177102', '00000000-0000-4000-8000-000000177001', '00000000-0000-4000-8000-000000177012', 'bw_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0, now()),
  ('00000000-0000-4000-8000-000000177103', '00000000-0000-4000-8000-000000177001', '00000000-0000-4000-8000-000000177011', 'book_binding', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0, now());

INSERT INTO public.order_files(id, submission_id, file_sequence, storage_scope, original_file_name, mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket, original_object_path, page_count, validation_status)
VALUES ('00000000-0000-4000-8000-000000177201', '00000000-0000-4000-8000-000000177101', 1, 'registered', 'bw-177.pdf', 'application/pdf', 'pdf', 1024, repeat('b',64), repeat('b',64), 'order-files', 'test/177/bw.pdf', 1, 'valid');

INSERT INTO public.file_analyses(id, file_id, service_code, status, engine_version, total_pages, summary, started_at, completed_at)
VALUES ('00000000-0000-4000-8000-000000177301', '00000000-0000-4000-8000-000000177201', 'bw_print', 'completed', 'afa-test-v8', 1, '{"algorithm_version":"bw-printable-visual-v8"}', now(), now());

INSERT INTO public.file_page_analyses(file_analysis_id, page_number, coverage_tier_id, tier_code_snapshot, tier_name_snapshot, has_graphic, black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct, analysis_payload)
SELECT '00000000-0000-4000-8000-000000177301', 1, t.id, t.tier_code, t.display_name, true, 7, 0, NULL,
  '{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}'::jsonb
FROM public.coverage_tiers AS t
WHERE t.service_code = 'bw_print' AND t.tier_code = 'bw_quarter';

SELECT pg_catalog.set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;
DO $guest$
DECLARE
  v_session uuid;
  v_token text;
  v_submission uuid;
BEGIN
  SELECT session_id, access_token INTO v_session, v_token
  FROM public.create_guest_session('00000000-0000-4000-8000-000000177001');
  v_submission := public.create_guest_submission(v_session, v_token, 'bw_print');
  PERFORM pg_catalog.set_config('swiftpress.test177_guest_submission', v_submission::text, true);
END;
$guest$;
RESET ROLE;

SELECT pg_catalog.set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000177011","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

SELECT extensions.lives_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-4000-8000-000000177101')$$,
  'Registered B&W calculate completes under the five-second regression guard'
);
RESET ROLE;
SELECT extensions.is(
  (SELECT total_amount FROM public.order_submissions WHERE id = '00000000-0000-4000-8000-000000177101'),
  6.00::numeric,
  'Registered B&W retains the historical PHP 6.00 fixture total'
);
SELECT extensions.ok(
  (SELECT calculation_snapshot->>'version' = '4'
      AND calculation_snapshot->>'algorithm_version' = 'bw-printable-visual-v8'
   FROM public.order_submissions WHERE id = '00000000-0000-4000-8000-000000177101'),
  'Registered B&W snapshot retains version 4 and V8'
);
SELECT extensions.is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-4000-8000-000000177101'),
  3::bigint,
  'Registered B&W writes the exact nonduplicated base visual and logo items'
);
SET LOCAL ROLE authenticated;
SELECT extensions.is(
  (public.get_registered_customer_bw_print_cost_preview('00000000-0000-4000-8000-000000177101')->>'total_amount')::numeric,
  6.00::numeric,
  'Registered B&W preview preserves the authoritative total'
);
SELECT extensions.lives_ok(
  $$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-4000-8000-000000177101')$$,
  'Registered B&W Proceed completes under the five-second regression guard'
);
RESET ROLE;
SELECT extensions.ok(
  (SELECT status = 'payment_pending' AND configuration_locked_at IS NOT NULL
   FROM public.order_submissions WHERE id = '00000000-0000-4000-8000-000000177101'),
  'Registered B&W Proceed locks the configuration and payment-pending state'
);
SET LOCAL ROLE authenticated;
SELECT extensions.lives_ok(
  $$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-4000-8000-000000177101')$$,
  'Repeated Registered B&W Proceed remains idempotent'
);
RESET ROLE;
SELECT extensions.is(
  (SELECT count(*) FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-4000-8000-000000177101'),
  3::bigint,
  'Repeated Registered B&W Proceed creates no duplicate cost items'
);
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-4000-8000-000000177102')$$,
  'P0002', 'SwiftPress B&W submission is not eligible for costing',
  'Registered B&W rejects another customer submission'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost(current_setting('swiftpress.test177_guest_submission')::uuid)$$,
  'P0002', 'SwiftPress B&W submission is not eligible for costing',
  'Registered B&W wrapper cannot operate on a Guest submission'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-4000-8000-000000177103')$$,
  'P0002', 'SwiftPress B&W submission is not eligible for costing',
  'Registered B&W rejects a wrong-service submission'
);

RESET ROLE;
SELECT * FROM extensions.finish();
ROLLBACK;
