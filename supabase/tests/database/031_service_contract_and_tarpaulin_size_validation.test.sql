BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION EXISTENCE AND CATALOG CONTRACTS
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.validate_service_contract()'
  ) IS NOT NULL,
  'service-contract validator exists'
);

SELECT ok(
  to_regprocedure(
    'public.validate_tarpaulin_size()'
  ) IS NOT NULL,
  'Tarpaulin-size validator exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS function_namespace
      ON function_namespace.oid =
        function_record.pronamespace
    JOIN pg_catalog.pg_roles AS owner_role
      ON owner_role.oid =
        function_record.proowner
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid =
        function_record.prolang
    WHERE function_namespace.nspname = 'public'
      AND function_record.proname =
        'validate_service_contract'
      AND function_record.pronargs = 0
      AND function_record.prorettype =
        'trigger'::regtype
      AND language_record.lanname = 'plpgsql'
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = false
      AND owner_role.rolname =
        'swiftpress_function_owner'
      AND function_record.proconfig =
        ARRAY['search_path=pg_catalog']::text[]
  ),
  1::bigint,
  'service validator has the exact approved catalog contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS function_namespace
      ON function_namespace.oid =
        function_record.pronamespace
    JOIN pg_catalog.pg_roles AS owner_role
      ON owner_role.oid =
        function_record.proowner
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid =
        function_record.prolang
    WHERE function_namespace.nspname = 'public'
      AND function_record.proname =
        'validate_tarpaulin_size'
      AND function_record.pronargs = 0
      AND function_record.prorettype =
        'trigger'::regtype
      AND language_record.lanname = 'plpgsql'
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = true
      AND owner_role.rolname =
        'swiftpress_function_owner'
      AND function_record.proconfig =
        ARRAY['search_path=pg_catalog']::text[]
  ),
  1::bigint,
  'Tarpaulin-size validator has the exact approved catalog contract'
);

-- ============================================================
-- TRIGGER CONTRACTS
-- ============================================================

WITH expected_trigger(
  trigger_name,
  table_name,
  function_name
) AS (
  VALUES
    (
      'validate_service_contract',
      'services',
      'validate_service_contract'
    ),
    (
      'validate_tarpaulin_size',
      'tarpaulin_sizes',
      'validate_tarpaulin_size'
    )
),
actual_trigger AS (
  SELECT
    trigger_record.tgname AS trigger_name,
    table_record.relname AS table_name,
    function_record.proname AS function_name,
    trigger_record.tgtype,
    trigger_record.tgenabled,
    trigger_record.tgisinternal
  FROM pg_catalog.pg_trigger AS trigger_record
  JOIN pg_catalog.pg_class AS table_record
    ON table_record.oid =
      trigger_record.tgrelid
  JOIN pg_catalog.pg_namespace AS table_namespace
    ON table_namespace.oid =
      table_record.relnamespace
  JOIN pg_catalog.pg_proc AS function_record
    ON function_record.oid =
      trigger_record.tgfoid
  WHERE table_namespace.nspname = 'public'
    AND trigger_record.tgname IN (
      'validate_service_contract',
      'validate_tarpaulin_size'
    )
)
SELECT is(
  (
    SELECT count(*)
    FROM expected_trigger AS expected
    JOIN actual_trigger AS actual
      USING (
        trigger_name,
        table_name,
        function_name
      )
    WHERE actual.tgtype = 23
      AND actual.tgenabled = 'O'
      AND actual.tgisinternal = false
  ),
  2::bigint,
  'both validators have exact enabled BEFORE INSERT OR UPDATE row triggers'
);

-- ============================================================
-- FUNCTION EXECUTION SECURITY
-- ============================================================

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS function_namespace
      ON function_namespace.oid =
        function_record.pronamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault(
          'f',
          function_record.proowner
        )
      )
    ) AS acl_record
    WHERE function_namespace.nspname = 'public'
      AND function_record.proname IN (
        'validate_service_contract',
        'validate_tarpaulin_size'
      )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC has no direct execution privilege on the validators'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM (
      VALUES
        ('anon'),
        ('authenticated'),
        ('service_role')
    ) AS application_role(role_name)
    CROSS JOIN (
      VALUES
        ('public.validate_service_contract()'),
        ('public.validate_tarpaulin_size()')
    ) AS function_identity(function_name)
    WHERE pg_catalog.has_function_privilege(
      application_role.role_name,
      function_identity.function_name,
      'EXECUTE'
    )
  ),
  'application roles have no effective direct execution privilege'
);

SELECT ok(
  (
    SELECT bool_and(
      pg_catalog.has_function_privilege(
        'swiftpress_function_owner',
        function_identity.function_name,
        'EXECUTE'
      )
    )
    FROM (
      VALUES
        ('public.validate_service_contract()'),
        ('public.validate_tarpaulin_size()')
    ) AS function_identity(function_name)
  ),
  'the protected function owner retains execution privilege'
);

-- ============================================================
-- LEAST-PRIVILEGE SETTINGS ACCESS
-- ============================================================

WITH expected_column(column_name) AS (
  VALUES
    ('id'),
    ('minimum_short_side_ft'),
    ('minimum_long_side_ft'),
    ('maximum_short_side_ft'),
    ('maximum_long_side_ft'),
    ('dimension_increment_ft')
)
SELECT is(
  (
    SELECT count(*)
    FROM expected_column AS expected
    JOIN information_schema.column_privileges AS actual
      ON actual.column_name =
        expected.column_name
    WHERE actual.grantee =
        'swiftpress_function_owner'
      AND actual.table_schema = 'public'
      AND actual.table_name =
        'tarpaulin_settings'
      AND actual.privilege_type = 'SELECT'
  ),
  6::bigint,
  'the protected owner can read the six required settings columns'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.column_privileges
    WHERE grantee =
        'swiftpress_function_owner'
      AND table_schema = 'public'
      AND table_name =
        'tarpaulin_settings'
      AND privilege_type = 'SELECT'
  ),
  6::bigint,
  'the protected owner has no extra settings column reads'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.table_privileges
    WHERE grantee =
        'swiftpress_function_owner'
      AND table_schema = 'public'
      AND table_name =
        'tarpaulin_settings'
      AND privilege_type IN (
        'INSERT',
        'UPDATE',
        'DELETE',
        'TRUNCATE',
        'TRIGGER',
        'REFERENCES'
      )

    UNION ALL

    SELECT 1
    FROM information_schema.column_privileges
    WHERE grantee =
        'swiftpress_function_owner'
      AND table_schema = 'public'
      AND table_name =
        'tarpaulin_settings'
      AND privilege_type IN (
        'INSERT',
        'UPDATE',
        'REFERENCES'
      )
  ),
  'the protected owner has no settings mutation privilege'
);

SELECT ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'the protected owner retains no CREATE privilege on public'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid =
        membership.roleid
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        membership.inherit_option = true
        OR membership.set_option = true
      )
  ),
  'the protected owner has no unsafe role membership'
);

-- ============================================================
-- REQUIRED TARPAULIN SETTINGS SINGLETON
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_settings
    WHERE id = 1
      AND measurement_unit = 'ft'
      AND minimum_short_side_ft = 1.00
      AND minimum_long_side_ft = 1.00
      AND maximum_short_side_ft = 6.00
      AND maximum_long_side_ft = 25.00
      AND minimum_billable_area_sq_ft = 1.00
      AND dimension_increment_ft = 1.00
      AND maximum_quantity = 10
      AND recommended_resolution_dpi = 150
      AND production_day_basis =
        'calendar_days'
      AND is_provisional = true
  ),
  1::bigint,
  'the required Tarpaulin settings singleton is established with approved defaults'
);

-- ============================================================
-- SERVICE CONTRACT VALIDATION
-- ============================================================

SELECT throws_ok(
  $$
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
    VALUES (
      'bw_print',
      'Invalid B&W Print 031',
      true,
      true,
      false,
      10,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'standard',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'B&W Print cannot disable AFA'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'colored_print',
      'Invalid Colored Print 031',
      true,
      false,
      true,
      10,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'standard',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'Colored Print cannot disable walk-in orders'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'book_binding',
      'Invalid Book Binding 031',
      false,
      true,
      true,
      10,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'standard',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'Book Binding cannot disable registered orders'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'photo_print',
      'Invalid Photo Print AFA 031',
      true,
      true,
      true,
      10,
      ARRAY['jpg'],
      ARRAY['image/jpeg'],
      'standard',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'Photo Print cannot enable AFA'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'photo_print',
      'Invalid Photo Print Walk-in 031',
      true,
      false,
      false,
      10,
      ARRAY['jpg'],
      ARRAY['image/jpeg'],
      'standard',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'Photo Print cannot disable walk-in orders'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'tarpaulin_printing',
      'Invalid Tarpaulin Walk-in 031',
      true,
      true,
      false,
      1,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'tarpaulin',
      'production_window'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin Printing cannot allow walk-in orders'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'tarpaulin_printing',
      'Invalid Tarpaulin Files 031',
      true,
      false,
      false,
      10,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'tarpaulin',
      'production_window'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin Printing requires exactly one file'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'tarpaulin_printing',
      'Invalid Tarpaulin Lane 031',
      true,
      false,
      false,
      1,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'standard',
      'production_window'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin Printing cannot use the Standard lane'
);

SELECT throws_ok(
  $$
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
    VALUES (
      'tarpaulin_printing',
      'Invalid Tarpaulin Estimate 031',
      true,
      false,
      false,
      1,
      ARRAY['pdf'],
      ARRAY['application/pdf'],
      'tarpaulin',
      'queue_based'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin Printing cannot use queue-based estimates'
);

SELECT lives_ok(
  $$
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
        ARRAY['pdf'],
        ARRAY['application/pdf'],
        'standard',
        'queue_based'
      ),
      (
        'colored_print',
        'Colored Print',
        true,
        true,
        true,
        12,
        ARRAY['pdf'],
        ARRAY['application/pdf'],
        'standard',
        'queue_based'
      ),
      (
        'book_binding',
        'Book Binding',
        true,
        true,
        true,
        8,
        ARRAY['pdf'],
        ARRAY['application/pdf'],
        'standard',
        'queue_based'
      ),
      (
        'photo_print',
        'Photo Print',
        true,
        true,
        false,
        10,
        ARRAY['jpg'],
        ARRAY['image/jpeg'],
        'standard',
        'queue_based'
      ),
      (
        'tarpaulin_printing',
        'Tarpaulin Printing',
        true,
        false,
        false,
        1,
        ARRAY['pdf'],
        ARRAY['application/pdf'],
        'tarpaulin',
        'production_window'
      )
    ON CONFLICT (code)
    DO UPDATE SET
      maximum_files = EXCLUDED.maximum_files
  $$,
  'all five approved service operational contracts are accepted'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE
      (
        code IN (
          'bw_print',
          'colored_print',
          'book_binding'
        )
        AND allows_registered_orders = true
        AND allows_walk_in_orders = true
        AND requires_afa = true
        AND queue_lane = 'standard'
        AND estimate_mode = 'queue_based'
      )
      OR
      (
        code = 'photo_print'
        AND allows_registered_orders = true
        AND allows_walk_in_orders = true
        AND requires_afa = false
        AND queue_lane = 'standard'
        AND estimate_mode = 'queue_based'
      )
      OR
      (
        code = 'tarpaulin_printing'
        AND allows_registered_orders = true
        AND allows_walk_in_orders = false
        AND requires_afa = false
        AND maximum_files = 1
        AND queue_lane = 'tarpaulin'
        AND estimate_mode =
          'production_window'
      )
  ),
  5::bigint,
  'all stored services retain approved operational contracts'
);

SELECT lives_ok(
  $$
    UPDATE public.services
    SET
      allowed_extensions =
        ARRAY['pdf', 'docx'],
      allowed_mime_types = ARRAY[
        'application/pdf',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
      ]
    WHERE code = 'bw_print'
  $$,
  'nonempty service-format configuration remains data-driven'
);

SELECT throws_ok(
  $$
    UPDATE public.services
    SET requires_afa = false
    WHERE code = 'bw_print'
  $$,
  '23514',
  NULL::text,
  'a document service cannot be updated to disable AFA'
);

SELECT throws_ok(
  $$
    UPDATE public.services
    SET allows_walk_in_orders = true
    WHERE code = 'tarpaulin_printing'
  $$,
  '23514',
  NULL::text,
  'Tarpaulin cannot be updated to allow walk-in orders'
);

-- ============================================================
-- TARPAULIN SIZE VALIDATION
-- ============================================================

DELETE FROM public.tarpaulin_settings;

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_missing_settings_031',
      1.00,
      1.00,
      'Missing Settings 031'
    )
  $$,
  '55000',
  NULL::text,
  'Tarpaulin sizes fail closed when settings are missing'
);

INSERT INTO public.tarpaulin_settings (
  id,
  minimum_short_side_ft,
  minimum_long_side_ft,
  maximum_short_side_ft,
  maximum_long_side_ft,
  dimension_increment_ft
)
VALUES (
  1,
  1.00,
  1.00,
  6.00,
  25.00,
  1.00
);

SELECT lives_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      id,
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      '00000000-0000-0000-0000-000000310101',
      'test_minimum_size_031',
      1.00,
      1.00,
      'Minimum Size 031'
    )
  $$,
  'the configured minimum size is accepted'
);

SELECT lives_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      id,
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      '00000000-0000-0000-0000-000000310102',
      'test_maximum_size_031',
      6.00,
      25.00,
      'Maximum Size 031'
    )
  $$,
  'the configured maximum size is accepted'
);

SELECT lives_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      id,
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      '00000000-0000-0000-0000-000000310103',
      'test_intermediate_size_031',
      2.00,
      3.00,
      'Intermediate Size 031'
    )
  $$,
  'an aligned intermediate size is accepted'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_below_minimum_031',
      0.50,
      0.50,
      'Below Minimum 031'
    )
  $$,
  '23514',
  NULL::text,
  'a size below the configured minimum is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_reversed_size_031',
      3.00,
      2.00,
      'Reversed Size 031'
    )
  $$,
  '23514',
  NULL::text,
  'reversed dimensions are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_short_above_maximum_031',
      7.00,
      7.00,
      'Short Above Maximum 031'
    )
  $$,
  '23514',
  NULL::text,
  'a short side above the configured maximum is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_long_above_maximum_031',
      6.00,
      26.00,
      'Long Above Maximum 031'
    )
  $$,
  '23514',
  NULL::text,
  'a long side above the configured maximum is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_short_increment_031',
      1.50,
      2.00,
      'Short Increment 031'
    )
  $$,
  '23514',
  NULL::text,
  'a short side outside the configured increment is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_long_increment_031',
      2.00,
      2.50,
      'Long Increment 031'
    )
  $$,
  '23514',
  NULL::text,
  'a long side outside the configured increment is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label,
      is_active
    )
    VALUES (
      'test_inactive_invalid_031',
      7.00,
      7.00,
      'Inactive Invalid 031',
      false
    )
  $$,
  '23514',
  NULL::text,
  'inactive sizes must still satisfy the dimension contract'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_sizes
    SET
      short_side_ft = 7.00,
      long_side_ft = 7.00
    WHERE id =
      '00000000-0000-0000-0000-000000310101'
  $$,
  '23514',
  NULL::text,
  'an existing size cannot be updated beyond the maximum'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_sizes
    SET long_side_ft = 3.50
    WHERE id =
      '00000000-0000-0000-0000-000000310103'
  $$,
  '23514',
  NULL::text,
  'an existing size cannot be updated off the increment'
);

SELECT * FROM finish();

ROLLBACK;
