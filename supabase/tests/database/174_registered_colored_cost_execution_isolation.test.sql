BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(30);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure,
     'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_colored_cost_owner'),
  2::bigint,
  'both Registered Colored engines use the narrow Colored owner'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(function_record.prosecdef)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure,
     'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure
   )),
  'both Registered Colored engines are SECURITY DEFINER'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     function_record.proconfig @> ARRAY['search_path=pg_catalog']
   )
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure,
     'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure
   )),
  'both Registered Colored engines use only pg_catalog on search_path'
);

SELECT extensions.ok(
  (SELECT provolatile = 's'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure)
  AND
  (SELECT provolatile = 'v'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure),
  'preview remains STABLE and calculation remains VOLATILE'
);

SELECT extensions.ok(
  (SELECT proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure),
  'Registered calculation engine retains the 60-second production timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute either Registered Colored engine'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure),
      ('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    CROSS JOIN (VALUES
      ('anon'), ('authenticated'), ('service_role')
    ) AS api(role_name)
    WHERE pg_catalog.has_function_privilege(
      api.role_name, engine.signature, 'EXECUTE'
    )
  ),
  'API roles cannot execute either Registered Colored engine'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
     'swiftpress_registered_order_owner', engine.signature, 'EXECUTE'
   ))
   FROM (VALUES
     ('public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure),
     ('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'only the Registered wrapper owner receives engine EXECUTE'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure,
     'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_registered_order_owner'),
  2::bigint,
  'public Registered wrappers retain their shared Registered owner'
);

SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'authenticated',
    'public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure,
    'EXECUTE'
  )
  AND pg_catalog.has_function_privilege(
    'authenticated',
    'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
    'EXECUTE'
  ),
  'authenticated retains only the intended public Registered wrapper boundary'
);

SELECT extensions.ok(
  (SELECT prosecdef AND proconfig @> ARRAY['search_path=pg_catalog']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure)
  AND
  (SELECT prosecdef
          AND proconfig @> ARRAY['search_path=pg_catalog']
          AND proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
  'public wrappers retain SECURITY DEFINER and safe function settings'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%get_registered_customer_colored_print_cost_preview_engine%'
          AND prosrc NOT LIKE '%FROM public.order_submissions%'
          AND prosrc NOT LIKE '%public.order_files%'
          AND prosrc NOT LIKE '%public.submission_cost_items%'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure),
  'Registered preview wrapper is a thin authenticated delegate'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%calculate_registered_customer_colored_print_cost_engine%'
          AND prosrc NOT LIKE '%FROM public.order_submissions%'
          AND prosrc NOT LIKE '%public.order_files%'
          AND prosrc NOT LIKE '%public.file_analyses%'
          AND prosrc NOT LIKE '%public.submission_cost_items%'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
  'Registered calculation wrapper is a thin authenticated delegate'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
          AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
          AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_colored_cost_owner')
  AND NOT pg_catalog.has_schema_privilege(
    'swiftpress_colored_cost_owner', 'public', 'CREATE'
  ),
  'narrow Colored owner remains restricted and has no schema CREATE'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_policy
   WHERE polroles @> ARRAY['swiftpress_colored_cost_owner'::regrole::oid]),
  9::bigint,
  'the existing nine narrow Colored policies remain the complete policy boundary'
);

SELECT extensions.ok(
  (SELECT count(*) = 3
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner) = 'swiftpress_colored_cost_owner')
  AND
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
     'swiftpress_function_owner', engine.signature, 'EXECUTE'
   ))
   FROM (VALUES
     ('public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'Guest narrow-engine ownership and wrapper EXECUTE contract are unchanged'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES (
  '00000000-0000-4000-8000-000000174001',
  'Registered Colored Isolation Branch 174',
  'QA 174',
  true
);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000174001';

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000174011',
    'authenticated', 'authenticated', 'colored-owner-174@example.invalid', '',
    pg_catalog.clock_timestamp(), '{}', '{}',
    pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
  ),
  (
    '00000000-0000-4000-8000-000000174012',
    'authenticated', 'authenticated', 'colored-other-174@example.invalid', '',
    pg_catalog.clock_timestamp(), '{}', '{}',
    pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
  );

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  (
    '00000000-0000-4000-8000-000000174011',
    'Colored Owner 174', 'customer', NULL, true
  ),
  (
    '00000000-0000-4000-8000-000000174012',
    'Colored Other 174', 'customer', NULL, true
  );

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, subtotal_amount, finishing_amount, addon_amount,
  total_amount, branch_locked_at, configuration_locked_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000174101',
    '00000000-0000-4000-8000-000000174001',
    '00000000-0000-4000-8000-000000174011',
    'colored_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0,
    pg_catalog.clock_timestamp(), NULL
  ),
  (
    '00000000-0000-4000-8000-000000174102',
    '00000000-0000-4000-8000-000000174001',
    '00000000-0000-4000-8000-000000174011',
    'bw_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0,
    pg_catalog.clock_timestamp(), NULL
  ),
  (
    '00000000-0000-4000-8000-000000174103',
    '00000000-0000-4000-8000-000000174001',
    '00000000-0000-4000-8000-000000174011',
    'colored_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0,
    pg_catalog.clock_timestamp(),
    pg_catalog.clock_timestamp()
  );

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES (
  '00000000-0000-4000-8000-000000174211',
  '00000000-0000-4000-8000-000000174101', 1, 'registered',
  'Registered-Colored-V5-174.pdf', 'application/pdf', 'pdf', 1000,
  repeat('c', 64), repeat('c', 64), 'order-files',
  'registered/174/colored/1', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000174311',
  '00000000-0000-4000-8000-000000174211',
  'colored_print', 'completed', 'swiftpress-integration-test-174', 1,
  '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,
  pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct,
  analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000174311', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, false, 2, 2, 10,
  '{
    "algorithm_version":"colored-printable-color-v5",
    "page_classification":"ACTUAL_COLOR",
    "pricing_family":"colored",
    "is_blank":false,
    "commercial_coverage_pct":10,
    "colored_pricing_coverage_pct":10,
    "color_detection_state":"DETECTED",
    "visual_content_state":"NOT_DETECTED",
    "visual_content_union_pct":0,
    "visual_surcharge_tier":null,
    "visual_only":false,
    "logo_coverage_pct":0,
    "logo_state":"NOT_DETECTED"
  }'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'colored_print'
  AND tier_record.tier_code = 'colored_minimum'
  AND tier_record.is_active;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000174011","role":"authenticated"}',
  true
);
SET LOCAL statement_timeout = '2s';
SET LOCAL ROLE authenticated;

DO $capture_calculation$
DECLARE
  started_at timestamptz;
  captured jsonb;
BEGIN
  started_at := pg_catalog.clock_timestamp();
  captured := public.calculate_registered_customer_colored_print_cost(
    '00000000-0000-4000-8000-000000174101'
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test174_calculation', captured::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test174_elapsed_ms',
    (
      1000 * extract(
        epoch FROM pg_catalog.clock_timestamp() - started_at
      )
    )::text,
    true
  );
END;
$capture_calculation$;

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_elapsed_ms')::numeric < 2000,
  pg_catalog.format(
    'Registered calculation completes under the bounded two-second guard (%s ms)',
    pg_catalog.current_setting('swiftpress.test174_elapsed_ms')
  )
);

SELECT extensions.is(
  (
    pg_catalog.current_setting('swiftpress.test174_calculation')::jsonb
      ->>'total_amount'
  )::numeric,
  5.00::numeric,
  'one-page colored_minimum Registered total remains exactly 5.00'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_calculation')::jsonb
    ?& ARRAY[
      'submission_id', 'status', 'is_locked', 'branch', 'service',
      'paper_size', 'paper_stock', 'paper_stock_display_name', 'quantity',
      'total_pages', 'printable_pages', 'blank_pages',
      'uses_provisional_configuration', 'calculation_snapshot', 'files',
      'finishing_items', 'cost_items', 'subtotal_amount',
      'finishing_amount', 'total_amount'
    ],
  'returned preview preserves the customer-safe parse contract'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_calculation')::jsonb
    #>> '{calculation_snapshot,version}' = '5'
  AND pg_catalog.current_setting('swiftpress.test174_calculation')::jsonb
    #>> '{calculation_snapshot,algorithm_version}'
      = 'colored-printable-color-v5',
  'calculation snapshot remains version 5 with the frozen V5 algorithm'
);

SELECT extensions.ok(
  (SELECT count(*) = 1
          AND min(line_amount) = 5.00
          AND bool_and(service_code = 'colored_print')
   FROM public.submission_cost_items
   WHERE submission_id = '00000000-0000-4000-8000-000000174101'),
  'calculation reconstructs exactly one 5.00 Colored cost item'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000174012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_cross_customer$
DECLARE
  captured_sqlstate text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_colored_print_cost(
      '00000000-0000-4000-8000-000000174101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test174_cross_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE;
    PERFORM pg_catalog.set_config(
      'swiftpress.test174_cross_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test174_cross_sqlstate', captured_sqlstate, true
    );
  END;
END;
$capture_cross_customer$;

RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting('swiftpress.test174_cross_succeeded')::boolean
  AND pg_catalog.current_setting('swiftpress.test174_cross_sqlstate') = 'P0002',
  'cross-customer Registered calculation fails closed'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims', '{"role":"service_role"}', true
);
SET LOCAL ROLE service_role;

DO $create_guest_submission$
DECLARE
  guest_session_id uuid;
  guest_access_token text;
  guest_submission_id uuid;
BEGIN
  SELECT created.session_id, created.access_token
  INTO guest_session_id, guest_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000174001'
  ) AS created;

  guest_submission_id := public.create_guest_submission(
    guest_session_id, guest_access_token, 'colored_print'
  );

  PERFORM pg_catalog.set_config(
    'swiftpress.test174_guest_submission_id',
    guest_submission_id::text,
    true
  );
END;
$create_guest_submission$;

RESET ROLE;

GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;

DO $capture_engine_denials$
DECLARE
  guest_submission_id uuid :=
    pg_catalog.current_setting('swiftpress.test174_guest_submission_id')::uuid;
  calc_guest_state text;
  preview_guest_state text;
  wrong_service_state text;
  locked_state text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_colored_print_cost_engine(
      '00000000-0000-4000-8000-000000174011',
      guest_submission_id
    );
    calc_guest_state := 'success';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS calc_guest_state = RETURNED_SQLSTATE;
  END;

  BEGIN
    PERFORM public.get_registered_customer_colored_print_cost_preview_engine(
      '00000000-0000-4000-8000-000000174011',
      guest_submission_id
    );
    preview_guest_state := 'success';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS preview_guest_state = RETURNED_SQLSTATE;
  END;

  BEGIN
    PERFORM public.calculate_registered_customer_colored_print_cost_engine(
      '00000000-0000-4000-8000-000000174011',
      '00000000-0000-4000-8000-000000174102'
    );
    wrong_service_state := 'success';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS wrong_service_state = RETURNED_SQLSTATE;
  END;

  BEGIN
    PERFORM public.calculate_registered_customer_colored_print_cost_engine(
      '00000000-0000-4000-8000-000000174011',
      '00000000-0000-4000-8000-000000174103'
    );
    locked_state := 'success';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS locked_state = RETURNED_SQLSTATE;
  END;

  PERFORM pg_catalog.set_config(
    'swiftpress.test174_calc_guest_state', calc_guest_state, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test174_preview_guest_state', preview_guest_state, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test174_wrong_service_state', wrong_service_state, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test174_locked_state', locked_state, true
  );
END;
$capture_engine_denials$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_calc_guest_state') = 'P0002',
  'Registered calculation engine rejects a Guest submission'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_preview_guest_state') = 'P0002',
  'Registered preview engine rejects a Guest submission'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_wrong_service_state') = 'P0002',
  'Registered calculation engine rejects the wrong service'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_locked_state') = 'P0002',
  'Registered calculation engine rejects a configuration-locked submission'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000174011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress.test174_proceed',
  public.proceed_registered_customer_colored_print_submission(
    '00000000-0000-4000-8000-000000174101'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress.test174_preview',
  public.get_registered_customer_colored_print_cost_preview(
    '00000000-0000-4000-8000-000000174101'
  )::text,
  true
);

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_proceed')::jsonb
    ->>'status' = 'payment_pending'
  AND (
    pg_catalog.current_setting('swiftpress.test174_proceed')::jsonb
      ->>'is_locked'
  )::boolean
  AND (
    pg_catalog.current_setting('swiftpress.test174_proceed')::jsonb
      ->>'total_amount'
  )::numeric = 5.00,
  'unchanged Proceed completes, locks, and retains the exact total'
);

SELECT extensions.ok(
  (SELECT status = 'payment_pending'
          AND configuration_locked_at IS NOT NULL
          AND total_amount = 5.00
          AND calculation_snapshot->>'locked_at' IS NOT NULL
          AND calculation_snapshot->>'locked_total_amount' = '5.00'
   FROM public.order_submissions
   WHERE id = '00000000-0000-4000-8000-000000174101'),
  'Proceed persists the valid payment-pending calculation snapshot'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test174_preview')::jsonb
    ->>'status' = 'payment_pending'
  AND (
    pg_catalog.current_setting('swiftpress.test174_preview')::jsonb
      ->>'total_amount'
  )::numeric = 5.00
  AND pg_catalog.current_setting('swiftpress.test174_preview')::jsonb
    #>> '{calculation_snapshot,version}' = '5',
  'Registered preview wrapper delegates successfully after Proceed'
);

SELECT * FROM extensions.finish();
ROLLBACK;
