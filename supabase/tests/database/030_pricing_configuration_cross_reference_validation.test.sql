BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION EXISTENCE
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.validate_coverage_range()'
  ) IS NOT NULL,
  'validate_coverage_range exists'
);

SELECT ok(
  to_regprocedure(
    'public.validate_photo_rate()'
  ) IS NOT NULL,
  'validate_photo_rate exists'
);

SELECT ok(
  to_regprocedure(
    'public.validate_document_rate()'
  ) IS NOT NULL,
  'validate_document_rate exists'
);

SELECT ok(
  to_regprocedure(
    'public.validate_tarpaulin_rate()'
  ) IS NOT NULL,
  'validate_tarpaulin_rate exists'
);

-- ============================================================
-- FUNCTION CATALOG CONTRACT
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM pg_catalog.pg_proc AS function_record
  JOIN pg_catalog.pg_namespace AS function_namespace
    ON function_namespace.oid =
      function_record.pronamespace
  JOIN pg_catalog.pg_roles AS owner_role
    ON owner_role.oid = function_record.proowner
  JOIN pg_catalog.pg_language AS language_record
    ON language_record.oid = function_record.prolang
  WHERE function_namespace.nspname = 'public'
    AND function_record.proname IN (
      'validate_coverage_range',
      'validate_photo_rate',
      'validate_document_rate',
      'validate_tarpaulin_rate'
    )
    AND pg_catalog.pg_get_function_identity_arguments(
      function_record.oid
    ) = ''
    AND function_record.prorettype =
      'trigger'::pg_catalog.regtype
    AND function_record.pronargs = 0
    AND function_record.prosecdef
    AND function_record.provolatile = 'v'
    AND language_record.lanname = 'plpgsql'
    AND owner_role.rolname =
      'swiftpress_function_owner'
    AND COALESCE(
      function_record.proconfig,
      ARRAY[]::text[]
    ) @> ARRAY['search_path=pg_catalog']::text[]
), 4::bigint,
  'all four functions have the approved catalog contract'
);

-- ============================================================
-- TRIGGER CATALOG CONTRACT
-- ============================================================

WITH expected_trigger (
  trigger_name,
  table_name,
  function_identity
) AS (
  VALUES
    (
      'validate_coverage_range',
      'coverage_tiers',
      'public.validate_coverage_range()'
    ),
    (
      'validate_photo_rate',
      'photo_print_rates',
      'public.validate_photo_rate()'
    ),
    (
      'validate_document_rate',
      'document_print_rates',
      'public.validate_document_rate()'
    ),
    (
      'validate_tarpaulin_rate',
      'tarpaulin_rates',
      'public.validate_tarpaulin_rate()'
    )
)
SELECT is((
  SELECT count(*)
  FROM expected_trigger AS expected
  JOIN pg_catalog.pg_class AS table_record
    ON table_record.relname = expected.table_name
  JOIN pg_catalog.pg_namespace AS table_namespace
    ON table_namespace.oid = table_record.relnamespace
   AND table_namespace.nspname = 'public'
  JOIN pg_catalog.pg_trigger AS trigger_record
    ON trigger_record.tgrelid = table_record.oid
   AND trigger_record.tgname = expected.trigger_name
  WHERE NOT trigger_record.tgisinternal
    AND trigger_record.tgenabled = 'O'
    AND trigger_record.tgtype = 23
    AND trigger_record.tgfoid =
      expected.function_identity::pg_catalog.regprocedure
), 4::bigint,
  'all four row-level BEFORE INSERT OR UPDATE triggers exist'
);

-- ============================================================
-- FUNCTION EXECUTION BOUNDARY
-- ============================================================

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault(
          'f',
          function_record.proowner
        )
      )
    ) AS privilege_record
    WHERE function_record.oid IN (
      'public.validate_coverage_range()'::pg_catalog.regprocedure,
      'public.validate_photo_rate()'::pg_catalog.regprocedure,
      'public.validate_document_rate()'::pg_catalog.regprocedure,
      'public.validate_tarpaulin_rate()'::pg_catalog.regprocedure
    )
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC has no direct execution privilege'
);

WITH protected_function(function_oid) AS (
  VALUES
    (
      'public.validate_coverage_range()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_photo_rate()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_document_rate()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_tarpaulin_rate()'::pg_catalog.regprocedure
    )
),
application_role(role_name) AS (
  VALUES
    ('anon'),
    ('authenticated'),
    ('service_role')
)
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM protected_function
    CROSS JOIN application_role
    WHERE pg_catalog.has_function_privilege(
      application_role.role_name,
      protected_function.function_oid,
      'EXECUTE'
    )
  ),
  'application roles have no direct execution privilege'
);

WITH protected_function(function_oid) AS (
  VALUES
    (
      'public.validate_coverage_range()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_photo_rate()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_document_rate()'::pg_catalog.regprocedure
    ),
    (
      'public.validate_tarpaulin_rate()'::pg_catalog.regprocedure
    )
)
SELECT ok(
  (
    SELECT bool_and(
      pg_catalog.has_function_privilege(
        'swiftpress_function_owner',
        protected_function.function_oid,
        'EXECUTE'
      )
    )
    FROM protected_function
  ),
  'the dedicated owner retains function execution'
);

-- ============================================================
-- LEAST-PRIVILEGE TABLE ACCESS
-- ============================================================

WITH expected_column (
  table_name,
  column_name
) AS (
  VALUES
    ('coverage_tiers', 'id'),
    ('coverage_tiers', 'service_code'),
    ('coverage_tiers', 'trigger_type'),
    ('coverage_tiers', 'minimum_coverage_pct'),
    ('coverage_tiers', 'maximum_coverage_pct'),
    ('coverage_tiers', 'is_active'),
    ('photo_print_options', 'id'),
    ('photo_print_options', 'category'),
    ('tarpaulin_sizes', 'id'),
    ('tarpaulin_sizes', 'is_active'),
    ('tarpaulin_materials', 'id'),
    ('tarpaulin_materials', 'is_active')
)
SELECT is((
  SELECT count(*)
  FROM expected_column AS expected
  JOIN information_schema.column_privileges AS privilege_record
    ON privilege_record.table_schema = 'public'
   AND privilege_record.table_name = expected.table_name
   AND privilege_record.column_name = expected.column_name
   AND privilege_record.grantee =
     'swiftpress_function_owner'
   AND privilege_record.privilege_type = 'SELECT'
), 12::bigint,
  'the function owner has all twelve required column reads'
);

SELECT is((
  SELECT count(*)
  FROM information_schema.table_privileges
  WHERE grantee = 'swiftpress_function_owner'
    AND table_schema = 'public'
    AND table_name IN (
      'coverage_tiers',
      'photo_print_options',
      'tarpaulin_sizes',
      'tarpaulin_materials'
    )
    AND privilege_type IN (
      'INSERT',
      'UPDATE',
      'DELETE',
      'TRUNCATE',
      'REFERENCES',
      'TRIGGER'
    )
), 0::bigint,
  'the function owner has no mutation privilege on parent tables'
);

SELECT ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'temporary public-schema CREATE privilege was revoked'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid = membership.roleid
    WHERE granted_role.rolname =
      'swiftpress_function_owner'
      AND (
        membership.inherit_option
        OR membership.set_option
      )
  ),
  'no persistent membership can inherit or assume the owner role'
);

-- ============================================================
-- BASE CONFIGURATION FIXTURES
-- ============================================================

INSERT INTO public.services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
)
VALUES
  (
    'bw_print',
    'B&W Print',
    true,
    true,
    true,
    10,
    ARRAY['pdf', 'docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based'
  ),
  (
    'colored_print',
    'Colored Print',
    true,
    true,
    true,
    10,
    ARRAY['pdf', 'docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based'
  )
ON CONFLICT (code) DO NOTHING;

-- Isolate the validator fixtures from production document-print percentage tiers while
-- preserving all test assertions. ROLLBACK restores the active configuration.
UPDATE public.coverage_tiers
SET is_active = false
WHERE service_code IN ('bw_print', 'colored_print')
  AND trigger_type = 'percentage_range'
  AND is_active;

-- ============================================================
-- COVERAGE-RANGE VALIDATION
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.coverage_tiers (
      id,
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct,
      maximum_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000300001',
      'bw_print',
      'range_a_030',
      'Range A 030',
      'percentage_range',
      0.00,
      20.00
    )
  $$,
  'the first active percentage range is accepted'
);

SELECT lives_ok(
  $$
    INSERT INTO public.coverage_tiers (
      id,
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct,
      maximum_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000300002',
      'bw_print',
      'range_b_030',
      'Range B 030',
      'percentage_range',
      20.01,
      40.00
    )
  $$,
  'a non-overlapping active range is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.coverage_tiers (
      id,
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct,
      maximum_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000300003',
      'bw_print',
      'overlap_030',
      'Overlap 030',
      'percentage_range',
      10.00,
      30.00
    )
  $$,
  '23514',
  NULL::text,
  'an overlapping active range is rejected'
);

SELECT lives_ok(
  $$
    INSERT INTO public.coverage_tiers (
      id,
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct,
      maximum_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000300004',
      'colored_print',
      'range_a_030',
      'Colored Range A 030',
      'percentage_range',
      0.00,
      20.00
    )
  $$,
  'the same range is allowed for another service'
);

SELECT lives_ok(
  $$
    INSERT INTO public.coverage_tiers (
      id,
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct,
      maximum_coverage_pct,
      is_active
    )
    VALUES (
      '00000000-0000-0000-0000-000000300005',
      'bw_print',
      'inactive_overlap_030',
      'Inactive Overlap 030',
      'percentage_range',
      5.00,
      15.00,
      false
    )
  $$,
  'an inactive overlapping range is preserved'
);

SELECT throws_ok(
  $$
    UPDATE public.coverage_tiers
    SET is_active = true
    WHERE id =
      '00000000-0000-0000-0000-000000300005'
  $$,
  '23514',
  NULL::text,
  'activating an overlapping range is rejected'
);

-- ============================================================
-- PHOTO-RATE VALIDATION FIXTURES
-- ============================================================

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  included_quantity,
  default_material,
  configuration
)
VALUES (
  '00000000-0000-0000-0000-000000300101',
  'package_030',
  'package',
  'Package 030',
  4,
  'glossy',
  '{"components":[{"size_code":"2x2","quantity":4}]}'::jsonb
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name
)
VALUES (
  '00000000-0000-0000-0000-000000300102',
  'loose_030',
  'loose_print',
  'Loose Print 030'
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  is_orderable
)
VALUES (
  '00000000-0000-0000-0000-000000300103',
  'studio_030',
  'studio_display_only',
  'Studio Display 030',
  false
);

-- ============================================================
-- PHOTO-RATE VALIDATION
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300111',
      '00000000-0000-0000-0000-000000300101',
      50.00
    )
  $$,
  'a package rate without material is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      material,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300112',
      '00000000-0000-0000-0000-000000300101',
      'glossy',
      50.00
    )
  $$,
  '23514',
  NULL::text,
  'a package rate with material is rejected'
);

SELECT lives_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      material,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300113',
      '00000000-0000-0000-0000-000000300102',
      'glossy',
      10.00
    )
  $$,
  'a loose-print rate with material is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300114',
      '00000000-0000-0000-0000-000000300102',
      10.00
    )
  $$,
  '23514',
  NULL::text,
  'a loose-print rate without material is rejected'
);

SELECT lives_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300115',
      '00000000-0000-0000-0000-000000300103',
      70.00
    )
  $$,
  'a studio display-only rate without material is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      id,
      photo_option_id,
      material,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300116',
      '00000000-0000-0000-0000-000000300103',
      'matte',
      70.00
    )
  $$,
  '23514',
  NULL::text,
  'a studio display-only rate with material is rejected'
);

-- ============================================================
-- DOCUMENT-RATE VALIDATION
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.document_print_rates (
      id,
      service_code,
      coverage_tier_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300201',
      'bw_print',
      '00000000-0000-0000-0000-000000300001',
      2.50
    )
  $$,
  'a B&W rate referencing a B&W tier is accepted'
);

SELECT lives_ok(
  $$
    INSERT INTO public.document_print_rates (
      id,
      service_code,
      paper_size,
      coverage_tier_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300202',
      'colored_print',
      'short',
      '00000000-0000-0000-0000-000000300004',
      5.00
    )
  $$,
  'a Colored Print rate referencing a Colored Print tier is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.document_print_rates (
      id,
      service_code,
      coverage_tier_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300203',
      'bw_print',
      '00000000-0000-0000-0000-000000300004',
      2.50
    )
  $$,
  '23514',
  NULL::text,
  'a document rate cannot reference another service tier'
);

-- ============================================================
-- TARPAULIN-RATE VALIDATION FIXTURES
-- ============================================================

INSERT INTO public.tarpaulin_sizes (
  id,
  code,
  short_side_ft,
  long_side_ft,
  display_label,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000300301',
    '2x3_030',
    2.00,
    3.00,
    '2 × 3 ft 030',
    true
  ),
  (
    '00000000-0000-0000-0000-000000300302',
    '4x5_inactive_030',
    4.00,
    5.00,
    '4 × 5 ft Inactive 030',
    false
  );

INSERT INTO public.tarpaulin_materials (
  id,
  code,
  display_name,
  weight_oz,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000300311',
    '10oz_030',
    '10 oz Active 030',
    10.00,
    true
  ),
  (
    '00000000-0000-0000-0000-000000300312',
    '13oz_inactive_030',
    '13 oz Inactive 030',
    13.00,
    false
  );

-- ============================================================
-- TARPAULIN-RATE VALIDATION
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      id,
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300321',
      '00000000-0000-0000-0000-000000300301',
      '00000000-0000-0000-0000-000000300311',
      150.00
    )
  $$,
  'an active rate with active parents is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      id,
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300322',
      '00000000-0000-0000-0000-000000300302',
      '00000000-0000-0000-0000-000000300311',
      200.00
    )
  $$,
  '23514',
  NULL::text,
  'an active rate with an inactive size is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      id,
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000300323',
      '00000000-0000-0000-0000-000000300301',
      '00000000-0000-0000-0000-000000300312',
      200.00
    )
  $$,
  '23514',
  NULL::text,
  'an active rate with an inactive material is rejected'
);

SELECT lives_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      id,
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount,
      is_active
    )
    VALUES (
      '00000000-0000-0000-0000-000000300324',
      '00000000-0000-0000-0000-000000300302',
      '00000000-0000-0000-0000-000000300312',
      200.00,
      false
    )
  $$,
  'an inactive rate may preserve inactive parents'
);

-- ============================================================
-- UPDATE-PATH REGRESSION TESTS
-- ============================================================

SELECT throws_ok(
  $$
    UPDATE public.photo_print_rates
    SET material = 'glossy'
    WHERE id =
      '00000000-0000-0000-0000-000000300111'
  $$,
  '23514',
  NULL::text,
  'updating a package rate to add material is rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.document_print_rates
    SET coverage_tier_id =
      '00000000-0000-0000-0000-000000300004'
    WHERE id =
      '00000000-0000-0000-0000-000000300201'
  $$,
  '23514',
  NULL::text,
  'updating a document rate to another service tier is rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_rates
    SET tarpaulin_size_id =
      '00000000-0000-0000-0000-000000300302'
    WHERE id =
      '00000000-0000-0000-0000-000000300321'
  $$,
  '23514',
  NULL::text,
  'updating an active rate to an inactive size is rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_rates
    SET is_active = true
    WHERE id =
      '00000000-0000-0000-0000-000000300324'
  $$,
  '23514',
  NULL::text,
  'activating a rate with inactive parents is rejected'
);

SELECT * FROM finish();

ROLLBACK;
