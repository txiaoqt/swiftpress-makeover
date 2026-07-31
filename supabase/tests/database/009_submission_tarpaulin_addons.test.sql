BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass(
    'public.submission_tarpaulin_addons'
  ) IS NOT NULL,
  'submission_tarpaulin_addons table exists'
);

SELECT ok(
  to_regtype(
    'public.tarpaulin_addon_charging_basis'
  ) IS NOT NULL,
  'Tarpaulin add-on charging-basis enum exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- EXACT 11-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_tarpaulin_addon_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_tarpaulin_addon_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  numeric_precision,
  numeric_scale
)
VALUES
  (
    1,
    'id',
    'pg_catalog',
    'uuid',
    'NO',
    true,
    NULL,
    NULL
  ),
  (
    2,
    'submission_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    NULL,
    NULL
  ),
  (
    3,
    'addon_code',
    'pg_catalog',
    'text',
    'NO',
    false,
    NULL,
    NULL
  ),
  (
    4,
    'selected_units',
    'pg_catalog',
    'numeric',
    'NO',
    true,
    14,
    4
  ),
  (
    5,
    'display_name_snapshot',
    'pg_catalog',
    'text',
    'NO',
    false,
    NULL,
    NULL
  ),
  (
    6,
    'charging_basis_snapshot',
    'public',
    'tarpaulin_addon_charging_basis',
    'NO',
    false,
    NULL,
    NULL
  ),
  (
    7,
    'minimum_extra_seconds_snapshot',
    'pg_catalog',
    'int4',
    'NO',
    true,
    32,
    0
  ),
  (
    8,
    'maximum_extra_seconds_snapshot',
    'pg_catalog',
    'int4',
    'NO',
    true,
    32,
    0
  ),
  (
    9,
    'is_provisional_snapshot',
    'pg_catalog',
    'bool',
    'NO',
    true,
    NULL,
    NULL
  ),
  (
    10,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    NULL,
    NULL
  ),
  (
    11,
    'updated_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    NULL,
    NULL
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
  ),
  11::bigint,
  'submission_tarpaulin_addons has exactly 11 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
  ),
  ARRAY[
    'id',
    'submission_id',
    'addon_code',
    'selected_units',
    'display_name_snapshot',
    'charging_basis_snapshot',
    'minimum_extra_seconds_snapshot',
    'maximum_extra_seconds_snapshot',
    'is_provisional_snapshot',
    'created_at',
    'updated_at'
  ]::text[],
  'Tarpaulin add-ons have the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_tarpaulin_addon_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name =
        'submission_tarpaulin_addons'
      AND actual.ordinal_position =
        expected.ordinal_position
      AND actual.column_name =
        expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (
        actual.column_default IS NOT NULL
      ) = expected.has_default
      AND actual.numeric_precision
        IS NOT DISTINCT FROM
          expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM
          expected.numeric_scale
  ),
  11::bigint,
  'all add-on columns match type, nullability, defaults, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name IN (
        'order_id',
        'amount',
        'unit_rate',
        'total_amount'
      )
  ),
  0::bigint,
  'Tarpaulin add-on selections do not duplicate order or cost-item fields'
);

-- ============================================================
-- DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT position(
      'gen_random_uuid()'
      IN replace(
        lower(column_default),
        'public.',
        ''
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name = 'id'
  ),
  'id defaults to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT position(
      '1.0000'
      IN column_default
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name = 'selected_units'
  ),
  'selected_units has the approved 1.0000 default'
);

SELECT ok(
  (
    SELECT column_default = '0'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name =
        'minimum_extra_seconds_snapshot'
  ),
  'minimum duration snapshot column defaults to zero'
);

SELECT ok(
  (
    SELECT column_default = '0'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name =
        'maximum_extra_seconds_snapshot'
  ),
  'maximum duration snapshot column defaults to zero'
);

SELECT ok(
  (
    SELECT replace(
      lower(column_default),
      '::boolean',
      ''
    ) = 'false'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name =
        'is_provisional_snapshot'
  ),
  'provisional snapshot column defaults to false'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(
        replace(column_default, 'pg_catalog.', '')
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(
        replace(column_default, 'pg_catalog.', '')
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_addons'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- EXACT PRIMARY KEY
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'submission_tarpaulin_addons_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.submission_tarpaulin_addons'
          ::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(
          constraint_record.conkey
        ) WITH ORDINALITY AS key_record(
          attnum,
          key_order
        )
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid =
            constraint_record.conrelid
          AND attribute_record.attnum =
            key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['id']::text[]
  ),
  'primary key is exactly id'
);

-- ============================================================
-- EXACT UNIQUE CONSTRAINT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'submission_tarpaulin_addons_submission_addon_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.submission_tarpaulin_addons'
          ::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(
          constraint_record.conkey
        ) WITH ORDINALITY AS key_record(
          attnum,
          key_order
        )
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid =
            constraint_record.conrelid
          AND attribute_record.attnum =
            key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY[
        'submission_id',
        'addon_code'
      ]::text[]
  ),
  'unique constraint is exactly submission_id plus addon_code'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
      'public.submission_tarpaulin_addons'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'exactly one table-level unique constraint exists'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW tarpaulin_addon_fk_catalog AS
SELECT
  constraint_record.conname,
  constraint_record.conrelid,
  constraint_record.confrelid,
  constraint_record.confdeltype,

  ARRAY(
    SELECT child_attribute.attname::text
    FROM unnest(
      constraint_record.conkey
    ) WITH ORDINALITY AS child_key(
      attnum,
      key_order
    )
    JOIN pg_attribute AS child_attribute
      ON child_attribute.attrelid =
        constraint_record.conrelid
      AND child_attribute.attnum =
        child_key.attnum
    ORDER BY child_key.key_order
  ) AS child_columns,

  ARRAY(
    SELECT parent_attribute.attname::text
    FROM unnest(
      constraint_record.confkey
    ) WITH ORDINALITY AS parent_key(
      attnum,
      key_order
    )
    JOIN pg_attribute AS parent_attribute
      ON parent_attribute.attrelid =
        constraint_record.confrelid
      AND parent_attribute.attnum =
        parent_key.attnum
    ORDER BY parent_key.key_order
  ) AS parent_columns

FROM pg_constraint AS constraint_record
WHERE constraint_record.contype = 'f'
  AND constraint_record.conrelid =
    'public.submission_tarpaulin_addons'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM tarpaulin_addon_fk_catalog
    WHERE conname =
      'submission_tarpaulin_addons_submission_fkey'
      AND confrelid =
        'public.order_submissions'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['submission_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'submission foreign key has the exact RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM tarpaulin_addon_fk_catalog
    WHERE conname =
      'submission_tarpaulin_addons_addon_fkey'
      AND confrelid =
        'public.tarpaulin_addon_options'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['addon_code']::text[]
      AND parent_columns =
        ARRAY['code']::text[]
  ),
  'add-on option foreign key has the exact RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM tarpaulin_addon_fk_catalog
  ),
  2::bigint,
  'submission_tarpaulin_addons has exactly two foreign keys'
);

-- ============================================================
-- EXACT CHECK CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.submission_tarpaulin_addons'::regclass
      AND conname =
        'submission_tarpaulin_addons_selected_units_check'
      AND contype = 'c'
      AND position(
        'selected_units >'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'selected-units positive constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.submission_tarpaulin_addons'::regclass
      AND conname =
        'submission_tarpaulin_addons_duration_range_check'
      AND contype = 'c'
      AND position(
        'maximum_extra_seconds_snapshot >='
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'minimum_extra_seconds_snapshot'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'duration range constraint exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
      'public.submission_tarpaulin_addons'::regclass
      AND contype = 'c'
  ),
  2::bigint,
  'exactly two CHECK constraints exist'
);

-- ============================================================
-- EXACT AUTOMATIC INDEX CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      indexname
      ORDER BY indexname
    )::text[]
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename =
        'submission_tarpaulin_addons'
  ),
  ARRAY[
    'submission_tarpaulin_addons_pkey',
    'submission_tarpaulin_addons_submission_addon_key'
  ]::text[],
  'only the primary-key and unique-constraint indexes exist'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
      'set_submission_tarpaulin_addons_updated_at'
      AND trigger_record.tgrelid =
        'public.submission_tarpaulin_addons'
          ::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgtype = 19
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
  ),
  'updated_at trigger is exactly BEFORE UPDATE FOR EACH ROW'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid =
      'public.submission_tarpaulin_addons'::regclass
      AND tgname =
        'set_submission_tarpaulin_addons_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one named add-on updated_at trigger exists'
);

-- ============================================================
-- CONFLICT-SAFE CONFIGURATION PREREQUISITES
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
VALUES (
  'tarpaulin_printing',
  'Tarpaulin Printing',
  true,
  false,
  false,
  1,
  ARRAY[
    'pdf',
    'docx',
    'png',
    'jpg',
    'jpeg'
  ],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'image/png',
    'image/jpeg'
  ],
  'tarpaulin',
  'production_window'
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE code = 'tarpaulin_printing'
      AND allows_registered_orders = true
      AND allows_walk_in_orders = false
      AND requires_afa = false
      AND maximum_files = 1
      AND queue_lane = 'tarpaulin'
      AND estimate_mode = 'production_window'
  ),
  1::bigint,
  'Tarpaulin service prerequisite matches its contract'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000090001',
  'Tarpaulin Add-on Regression Branch 009',
  'Tarpaulin Add-on Regression Address 009',
  true
)
ON CONFLICT DO NOTHING;

INSERT INTO auth.users (
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000090002',
  'authenticated',
  'authenticated',
  'swiftpress-tarpaulin-addon-test-009@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT DO NOTHING;

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
VALUES (
  '00000000-0000-0000-0000-000000090002',
  'Tarpaulin Add-on Customer 009',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000090002'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'test customer matches its customer contract'
);

INSERT INTO public.tarpaulin_sizes (
  id,
  code,
  short_side_ft,
  long_side_ft,
  display_label,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000090010',
  'test_5x24_ft_009',
  5.00,
  24.00,
  '5 × 24 ft Test 009',
  true,
  false
)
ON CONFLICT DO NOTHING;

INSERT INTO public.tarpaulin_materials (
  id,
  code,
  display_name,
  weight_oz,
  is_default,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000090020',
  'test_11oz_material_009',
  'Test 11 oz Material 009',
  11.00,
  false,
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_sizes
    WHERE id =
      '00000000-0000-0000-0000-000000090010'
      AND area_sq_ft = 120.00
      AND is_active = true
  ),
  1::bigint,
  'test Tarpaulin size is available'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_materials
    WHERE id =
      '00000000-0000-0000-0000-000000090020'
      AND weight_oz = 11.00
      AND is_active = true
  ),
  1::bigint,
  'test Tarpaulin material is available'
);

INSERT INTO public.tarpaulin_addon_options (
  code,
  display_name,
  charging_basis,
  is_default,
  is_active,
  is_provisional
)
VALUES
(
  'four_corner_eyelets',
  'Four-Corner Eyelets Test 009',
  'included_in_base',
  true,
  true,
  false
),
(
  'perimeter_eyelets',
  'Perimeter Eyelets Test 009',
  'per_eyelet',
  false,
  true,
  false
),
(
  'hemming_all_sides',
  'Hemming All Sides Test 009',
  'per_linear_foot',
  false,
  true,
  false
),
(
  'layout_design',
  'Layout and Design Test 009',
  'per_submission',
  false,
  true,
  false
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_addon_options
    WHERE (
      code = 'four_corner_eyelets'
      AND charging_basis = 'included_in_base'
      AND is_default = true
      AND is_active = true
      AND is_provisional = false
    )
    OR (
      code = 'perimeter_eyelets'
      AND charging_basis = 'per_eyelet'
      AND is_default = false
      AND is_active = true
      AND is_provisional = false
    )
    OR (
      code = 'hemming_all_sides'
      AND charging_basis = 'per_linear_foot'
      AND is_default = false
      AND is_active = true
      AND is_provisional = false
    )
    OR (
      code = 'layout_design'
      AND charging_basis = 'per_submission'
      AND is_default = false
      AND is_active = true
      AND is_provisional = false
    )
  ),
  4::bigint,
  'all four add-on options match their exact charging and provisional contracts'
);

INSERT INTO public.tarpaulin_addon_rates (
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds,
  is_active,
  is_provisional
)
SELECT
  'four_corner_eyelets',
  0.00,
  0,
  0,
  true,
  false
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'four_corner_eyelets'
    AND is_active = true
);

INSERT INTO public.tarpaulin_addon_rates (
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds,
  is_active,
  is_provisional
)
SELECT
  'perimeter_eyelets',
  5.00,
  0,
  0,
  true,
  true
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'perimeter_eyelets'
    AND is_active = true
);

INSERT INTO public.tarpaulin_addon_rates (
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds,
  is_active,
  is_provisional
)
SELECT
  'hemming_all_sides',
  10.00,
  0,
  0,
  true,
  true
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'hemming_all_sides'
    AND is_active = true
);

INSERT INTO public.tarpaulin_addon_rates (
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds,
  is_active,
  is_provisional
)
SELECT
  'layout_design',
  300.00,
  86400,
  172800,
  true,
  false
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'layout_design'
    AND is_active = true
);

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_addon_rates
    WHERE (
      addon_code = 'four_corner_eyelets'
      AND amount = 0.00
      AND minimum_extra_seconds = 0
      AND maximum_extra_seconds = 0
      AND is_active = true
      AND is_provisional = false
    )
    OR (
      addon_code = 'perimeter_eyelets'
      AND amount = 5.00
      AND minimum_extra_seconds = 0
      AND maximum_extra_seconds = 0
      AND is_active = true
      AND is_provisional = true
    )
    OR (
      addon_code = 'hemming_all_sides'
      AND amount = 10.00
      AND minimum_extra_seconds = 0
      AND maximum_extra_seconds = 0
      AND is_active = true
      AND is_provisional = true
    )
    OR (
      addon_code = 'layout_design'
      AND amount = 300.00
      AND minimum_extra_seconds = 86400
      AND maximum_extra_seconds = 172800
      AND is_active = true
      AND is_provisional = false
    )
  ),
  4::bigint,
  'all four add-on rates match their exact amount, duration, and provisional contracts'
);

-- ============================================================
-- SUBMISSION AND DETAIL PREREQUISITES
-- ============================================================

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  quantity,
  calculation_snapshot
)
VALUES
(
  '00000000-0000-0000-0000-000000090101',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  2,
  '{"source":"test_009","submission":1}'::jsonb
),
(
  '00000000-0000-0000-0000-000000090102',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  2,
  '{"source":"test_009","submission":2}'::jsonb
),
(
  '00000000-0000-0000-0000-000000090103',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_009","submission":3}'::jsonb
),
(
  '00000000-0000-0000-0000-000000090104',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_009","submission":4}'::jsonb
),
(
  '00000000-0000-0000-0000-000000090105',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_009","submission":5}'::jsonb
),
(
  '00000000-0000-0000-0000-000000090106',
  '00000000-0000-0000-0000-000000090001',
  '00000000-0000-0000-0000-000000090002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_009","submission":6}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000090101',
      '00000000-0000-0000-0000-000000090102',
      '00000000-0000-0000-0000-000000090103',
      '00000000-0000-0000-0000-000000090104',
      '00000000-0000-0000-0000-000000090105',
      '00000000-0000-0000-0000-000000090106'
    )
      AND service_code = 'tarpaulin_printing'
      AND order_type = 'registered'
  ),
  6::bigint,
  'all six add-on test submissions match Tarpaulin contracts'
);

INSERT INTO public.submission_tarpaulin_details (
  submission_id,
  tarpaulin_size_id,
  tarpaulin_material_id,
  requested_width_ft,
  requested_height_ft,
  size_label_snapshot,
  material_name_snapshot,
  material_weight_oz_snapshot
)
SELECT
  submission_id,
  '00000000-0000-0000-0000-000000090010',
  '00000000-0000-0000-0000-000000090020',
  24.00,
  5.00,
  '5 × 24 ft Test 009',
  'Test 11 oz Material 009',
  11.00
FROM unnest(
  ARRAY[
    '00000000-0000-0000-0000-000000090101',
    '00000000-0000-0000-0000-000000090102',
    '00000000-0000-0000-0000-000000090103',
    '00000000-0000-0000-0000-000000090104',
    '00000000-0000-0000-0000-000000090105',
    '00000000-0000-0000-0000-000000090106'
  ]::uuid[]
) AS fixture(submission_id)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_tarpaulin_details
    WHERE submission_id IN (
      '00000000-0000-0000-0000-000000090101',
      '00000000-0000-0000-0000-000000090102',
      '00000000-0000-0000-0000-000000090103',
      '00000000-0000-0000-0000-000000090104',
      '00000000-0000-0000-0000-000000090105',
      '00000000-0000-0000-0000-000000090106'
    )
      AND area_sq_ft = 120.00
      AND perimeter_ft = 58.00
  ),
  6::bigint,
  'all six submissions have matching Tarpaulin details'
);

-- ============================================================
-- VALID AUTHORITATIVE SNAPSHOT STORAGE
-- ============================================================

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  selected_units,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot
)
SELECT
  submission_record.id,
  option_record.code,
  (4 * submission_record.quantity)::numeric,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  )
FROM public.order_submissions AS submission_record
JOIN public.tarpaulin_addon_options AS option_record
  ON option_record.code = 'four_corner_eyelets'
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000090101';

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  selected_units,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot
)
SELECT
  submission_record.id,
  option_record.code,
  (
    detail_record.perimeter_ft
    * submission_record.quantity
  )::numeric,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  )
FROM public.order_submissions AS submission_record
JOIN public.submission_tarpaulin_details AS detail_record
  ON detail_record.submission_id = submission_record.id
JOIN public.tarpaulin_addon_options AS option_record
  ON option_record.code = 'hemming_all_sides'
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000090101';

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  selected_units,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot
)
SELECT
  submission_record.id,
  option_record.code,
  1.0000,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  )
FROM public.order_submissions AS submission_record
JOIN public.tarpaulin_addon_options AS option_record
  ON option_record.code = 'layout_design'
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000090101';

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  selected_units,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot
)
SELECT
  submission_record.id,
  option_record.code,
  (
    GREATEST(
      4::numeric,
      CEIL(detail_record.perimeter_ft / 2)
    )
    * submission_record.quantity
  )::numeric,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  )
FROM public.order_submissions AS submission_record
JOIN public.submission_tarpaulin_details AS detail_record
  ON detail_record.submission_id = submission_record.id
JOIN public.tarpaulin_addon_options AS option_record
  ON option_record.code = 'perimeter_eyelets'
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000090102';

SELECT is(
  (
    SELECT selected_units
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090101'
      AND addon_code = 'four_corner_eyelets'
  ),
  8.0000::numeric,
  'four-corner eyelet snapshot stores four units per copy'
);

SELECT is(
  (
    SELECT selected_units
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090102'
      AND addon_code = 'perimeter_eyelets'
  ),
  58.0000::numeric,
  'perimeter eyelet snapshot stores calculated eyelet units'
);

SELECT is(
  (
    SELECT selected_units
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090101'
      AND addon_code = 'hemming_all_sides'
  ),
  116.0000::numeric,
  'hemming snapshot stores perimeter multiplied by quantity'
);

SELECT is(
  (
    SELECT selected_units
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090101'
      AND addon_code = 'layout_design'
  ),
  1.0000::numeric,
  'layout and design stores one submission unit'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_tarpaulin_addons AS selection_record
    JOIN public.tarpaulin_addon_options AS option_record
      ON option_record.code =
        selection_record.addon_code
    JOIN public.tarpaulin_addon_rates AS rate_record
      ON rate_record.addon_code =
        selection_record.addon_code
      AND rate_record.is_active = true
    WHERE selection_record.submission_id IN (
      '00000000-0000-0000-0000-000000090101',
      '00000000-0000-0000-0000-000000090102'
    )
      AND selection_record.display_name_snapshot =
        option_record.display_name
      AND selection_record.charging_basis_snapshot =
        option_record.charging_basis
      AND selection_record.minimum_extra_seconds_snapshot =
        rate_record.minimum_extra_seconds
      AND selection_record.maximum_extra_seconds_snapshot =
        rate_record.maximum_extra_seconds
      AND selection_record.is_provisional_snapshot =
        (
          option_record.is_provisional
          OR rate_record.is_provisional
        )
  ),
  4::bigint,
  'valid add-on rows preserve authoritative option and rate snapshots'
);

-- ============================================================
-- DEFAULT BEHAVIOR
-- ============================================================

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot
)
SELECT
  '00000000-0000-0000-0000-000000090103',
  option_record.code,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  )
FROM public.tarpaulin_addon_options AS option_record
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE option_record.code = 'layout_design';

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  'id receives a generated UUID'
);

SELECT is(
  (
    SELECT selected_units
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  1.0000::numeric,
  'selected_units defaults to 1.0000'
);

SELECT is(
  (
    SELECT minimum_extra_seconds_snapshot
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  86400,
  'layout and design preserves the authoritative one-day minimum duration snapshot'
);

SELECT is(
  (
    SELECT maximum_extra_seconds_snapshot
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  172800,
  'layout and design preserves the authoritative two-day maximum duration snapshot'
);

SELECT is(
  (
    SELECT is_provisional_snapshot
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  false,
  'layout and design preserves the authoritative nonprovisional snapshot'
);

SELECT ok(
  (
    SELECT created_at = now()
      AND updated_at = now()
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090103'
      AND addon_code = 'layout_design'
  ),
  'timestamps default to now()'
);

-- ============================================================
-- SAME ADD-ON UNIQUENESS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot
    )
    SELECT
      '00000000-0000-0000-0000-000000090101',
      option_record.code,
      1.0000,
      option_record.display_name,
      option_record.charging_basis
    FROM public.tarpaulin_addon_options AS option_record
    WHERE option_record.code = 'layout_design'
  $$,
  '23505',
  NULL::text,
  'the same add-on cannot be selected twice for one submission'
);

-- ============================================================
-- CHECK-CONSTRAINT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot
    )
    SELECT
      '00000000-0000-0000-0000-000000090104',
      option_record.code,
      0,
      option_record.display_name,
      option_record.charging_basis
    FROM public.tarpaulin_addon_options AS option_record
    WHERE option_record.code = 'layout_design'
  $$,
  '23514',
  NULL::text,
  'selected_units rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot
    )
    SELECT
      '00000000-0000-0000-0000-000000090104',
      option_record.code,
      -1,
      option_record.display_name,
      option_record.charging_basis
    FROM public.tarpaulin_addon_options AS option_record
    WHERE option_record.code = 'hemming_all_sides'
  $$,
  '23514',
  NULL::text,
  'selected_units rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot,
      minimum_extra_seconds_snapshot,
      maximum_extra_seconds_snapshot
    )
    SELECT
      '00000000-0000-0000-0000-000000090104',
      option_record.code,
      29.0000,
      option_record.display_name,
      option_record.charging_basis,
      10,
      5
    FROM public.tarpaulin_addon_options AS option_record
    WHERE option_record.code = 'perimeter_eyelets'
  $$,
  '23514',
  NULL::text,
  'maximum duration cannot be below minimum duration'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot
    )
    SELECT
      '00000000-0000-0000-0000-000000099999',
      option_record.code,
      1.0000,
      option_record.display_name,
      option_record.charging_basis
    FROM public.tarpaulin_addon_options AS option_record
    WHERE option_record.code = 'layout_design'
  $$,
  '23503',
  NULL::text,
  'unknown submissions are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_tarpaulin_addons (
      submission_id,
      addon_code,
      selected_units,
      display_name_snapshot,
      charging_basis_snapshot
    )
    VALUES (
      '00000000-0000-0000-0000-000000090104',
      'unknown_addon_009',
      1.0000,
      'Unknown Add-on 009',
      'per_submission'
    )
  $$,
  '23503',
  NULL::text,
  'unknown add-on codes are rejected'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000090101'
  $$,
  '23503',
  NULL::text,
  'referenced submissions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_addon_options
    WHERE code = 'layout_design'
  $$,
  '23503',
  NULL::text,
  'referenced add-on options cannot be deleted'
);

-- ============================================================
-- UPDATED_AT BEHAVIOR
-- ============================================================

INSERT INTO public.submission_tarpaulin_addons (
  submission_id,
  addon_code,
  selected_units,
  display_name_snapshot,
  charging_basis_snapshot,
  minimum_extra_seconds_snapshot,
  maximum_extra_seconds_snapshot,
  is_provisional_snapshot,
  created_at,
  updated_at
)
SELECT
  '00000000-0000-0000-0000-000000090106',
  option_record.code,
  1.0000,
  option_record.display_name,
  option_record.charging_basis,
  rate_record.minimum_extra_seconds,
  rate_record.maximum_extra_seconds,
  (
    option_record.is_provisional
    OR rate_record.is_provisional
  ),
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
FROM public.tarpaulin_addon_options AS option_record
JOIN public.tarpaulin_addon_rates AS rate_record
  ON rate_record.addon_code = option_record.code
  AND rate_record.is_active = true
WHERE option_record.code = 'layout_design';

SELECT is(
  (
    SELECT updated_at
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090106'
      AND addon_code = 'layout_design'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.submission_tarpaulin_addons
SET
  selected_units = 1.0000,
  updated_at = '1999-01-01 00:00:00+00'
WHERE submission_id =
  '00000000-0000-0000-0000-000000090106'
  AND addon_code = 'layout_design';

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090106'
      AND addon_code = 'layout_design'
  ),
  'database trigger overrides a stale updated_at value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.submission_tarpaulin_addons
    WHERE submission_id =
      '00000000-0000-0000-0000-000000090106'
      AND addon_code = 'layout_design'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;