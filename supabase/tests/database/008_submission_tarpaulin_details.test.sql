BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass(
    'public.submission_tarpaulin_details'
  ) IS NOT NULL,
  'submission_tarpaulin_details table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COMPLETE 13-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_tarpaulin_detail_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  is_generated text NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_tarpaulin_detail_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  is_generated,
  numeric_precision,
  numeric_scale
)
VALUES
  (
    1,
    'submission_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NEVER',
    NULL,
    NULL
  ),
  (
    2,
    'tarpaulin_size_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NEVER',
    NULL,
    NULL
  ),
  (
    3,
    'tarpaulin_material_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NEVER',
    NULL,
    NULL
  ),
  (
    4,
    'requested_width_ft',
    'pg_catalog',
    'numeric',
    'NO',
    false,
    'NEVER',
    8,
    2
  ),
  (
    5,
    'requested_height_ft',
    'pg_catalog',
    'numeric',
    'NO',
    false,
    'NEVER',
    8,
    2
  ),
  (
    6,
    'area_sq_ft',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'ALWAYS',
    12,
    2
  ),
  (
    7,
    'perimeter_ft',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'ALWAYS',
    12,
    2
  ),
  (
    8,
    'size_label_snapshot',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NEVER',
    NULL,
    NULL
  ),
  (
    9,
    'material_name_snapshot',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NEVER',
    NULL,
    NULL
  ),
  (
    10,
    'material_weight_oz_snapshot',
    'pg_catalog',
    'numeric',
    'NO',
    false,
    'NEVER',
    6,
    2
  ),
  (
    11,
    'is_provisional_snapshot',
    'pg_catalog',
    'bool',
    'NO',
    true,
    'NEVER',
    NULL,
    NULL
  ),
  (
    12,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NEVER',
    NULL,
    NULL
  ),
  (
    13,
    'updated_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NEVER',
    NULL,
    NULL
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_details'
  ),
  13::bigint,
  'submission_tarpaulin_details has exactly 13 columns'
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
        'submission_tarpaulin_details'
  ),
  ARRAY[
    'submission_id',
    'tarpaulin_size_id',
    'tarpaulin_material_id',
    'requested_width_ft',
    'requested_height_ft',
    'area_sq_ft',
    'perimeter_ft',
    'size_label_snapshot',
    'material_name_snapshot',
    'material_weight_oz_snapshot',
    'is_provisional_snapshot',
    'created_at',
    'updated_at'
  ]::text[],
  'Tarpaulin details have the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_tarpaulin_detail_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name =
        'submission_tarpaulin_details'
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
      AND actual.is_generated =
        expected.is_generated
      AND actual.numeric_precision
        IS NOT DISTINCT FROM
          expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM
          expected.numeric_scale
  ),
  13::bigint,
  'all Tarpaulin-detail columns match type, nullability, defaults, generation, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_details'
      AND column_name IN (
        'id',
        'quantity',
        'order_id'
      )
  ),
  0::bigint,
  'Tarpaulin details do not duplicate id, quantity, or order_id'
);

-- ============================================================
-- GENERATED-COLUMN CONTRACT
-- ============================================================

SELECT ok(
  (
    SELECT
      is_nullable = 'YES'
      AND is_generated = 'ALWAYS'
      AND generation_expression IS NOT NULL
      AND position(
        'requested_width_ft'
        IN generation_expression
      ) > 0
      AND position(
        'requested_height_ft'
        IN generation_expression
      ) > 0
      AND numeric_precision = 12
      AND numeric_scale = 2
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_details'
      AND column_name = 'area_sq_ft'
  ),
  'area_sq_ft has the exact generated-column catalog contract'
);

SELECT ok(
  (
    SELECT
      is_nullable = 'YES'
      AND is_generated = 'ALWAYS'
      AND generation_expression IS NOT NULL
      AND position(
        'requested_width_ft'
        IN generation_expression
      ) > 0
      AND position(
        'requested_height_ft'
        IN generation_expression
      ) > 0
      AND numeric_precision = 12
      AND numeric_scale = 2
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name =
        'submission_tarpaulin_details'
      AND column_name = 'perimeter_ft'
  ),
  'perimeter_ft has the exact generated-column catalog contract'
);

-- ============================================================
-- DEFAULT CONTRACT
-- ============================================================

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
        'submission_tarpaulin_details'
      AND column_name =
        'is_provisional_snapshot'
  ),
  'is_provisional_snapshot defaults to false'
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
        'submission_tarpaulin_details'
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
        'submission_tarpaulin_details'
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
        'submission_tarpaulin_details_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.submission_tarpaulin_details'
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
      ) = ARRAY['submission_id']::text[]
  ),
  'primary key is exactly submission_id'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW tarpaulin_detail_fk_catalog AS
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
    'public.submission_tarpaulin_details'
      ::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM tarpaulin_detail_fk_catalog
    WHERE conname =
      'submission_tarpaulin_details_submission_fkey'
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
    FROM tarpaulin_detail_fk_catalog
    WHERE conname =
      'submission_tarpaulin_details_size_fkey'
      AND confrelid =
        'public.tarpaulin_sizes'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['tarpaulin_size_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'Tarpaulin-size foreign key has the exact RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM tarpaulin_detail_fk_catalog
    WHERE conname =
      'submission_tarpaulin_details_material_fkey'
      AND confrelid =
        'public.tarpaulin_materials'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['tarpaulin_material_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'Tarpaulin-material foreign key has the exact RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM tarpaulin_detail_fk_catalog
  ),
  3::bigint,
  'submission_tarpaulin_details has exactly three foreign keys'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
      'set_submission_tarpaulin_details_updated_at'
      AND trigger_record.tgrelid =
        'public.submission_tarpaulin_details'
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
      'public.submission_tarpaulin_details'
        ::regclass
      AND tgname =
        'set_submission_tarpaulin_details_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one named Tarpaulin-detail updated_at trigger exists'
);

-- ============================================================
-- CONFLICT-SAFE PREREQUISITES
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
      AND display_name = 'Tarpaulin Printing'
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
  '00000000-0000-0000-0000-000000080001',
  'Tarpaulin Detail Regression Branch 008',
  'Tarpaulin Detail Regression Address 008',
  true
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000080001'
      AND name =
        'Tarpaulin Detail Regression Branch 008'
      AND is_active = true
  ),
  1::bigint,
  'test branch matches its exact contract'
);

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
  '00000000-0000-0000-0000-000000080002',
  'authenticated',
  'authenticated',
  'swiftpress-tarpaulin-detail-test-008@example.invalid',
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
  '00000000-0000-0000-0000-000000080002',
  'Tarpaulin Detail Customer 008',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000080002'
      AND full_name =
        'Tarpaulin Detail Customer 008'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'test customer matches its exact contract'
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
  '00000000-0000-0000-0000-000000080010',
  'test_5x24_ft_008',
  5.00,
  24.00,
  '5 × 24 ft Test 008',
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_sizes
    WHERE id =
      '00000000-0000-0000-0000-000000080010'
      AND code = 'test_5x24_ft_008'
      AND short_side_ft = 5.00
      AND long_side_ft = 24.00
      AND area_sq_ft = 120.00
      AND is_active = true
      AND is_provisional = false
  ),
  1::bigint,
  'test Tarpaulin size matches its exact contract'
);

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
  '00000000-0000-0000-0000-000000080020',
  'test_11oz_material_008',
  'Test 11 oz Material 008',
  11.00,
  false,
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_materials
    WHERE id =
      '00000000-0000-0000-0000-000000080020'
      AND code = 'test_11oz_material_008'
      AND display_name =
        'Test 11 oz Material 008'
      AND weight_oz = 11.00
      AND is_default = false
      AND is_active = true
      AND is_provisional = false
  ),
  1::bigint,
  'test Tarpaulin material matches its exact contract'
);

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
  '00000000-0000-0000-0000-000000080101',
  '00000000-0000-0000-0000-000000080001',
  '00000000-0000-0000-0000-000000080002',
  'tarpaulin_printing',
  'registered',
  2,
  '{"source":"test_008","submission":1}'::jsonb
),
(
  '00000000-0000-0000-0000-000000080102',
  '00000000-0000-0000-0000-000000080001',
  '00000000-0000-0000-0000-000000080002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_008","submission":2}'::jsonb
),
(
  '00000000-0000-0000-0000-000000080103',
  '00000000-0000-0000-0000-000000080001',
  '00000000-0000-0000-0000-000000080002',
  'tarpaulin_printing',
  'registered',
  1,
  '{"source":"test_008","submission":3}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000080101',
      '00000000-0000-0000-0000-000000080102',
      '00000000-0000-0000-0000-000000080103'
    )
      AND branch_id =
        '00000000-0000-0000-0000-000000080001'
      AND customer_id =
        '00000000-0000-0000-0000-000000080002'
      AND service_code = 'tarpaulin_printing'
      AND order_type = 'registered'
  ),
  3::bigint,
  'all test submissions match their Tarpaulin contracts'
);

-- ============================================================
-- DEFAULTS AND GENERATED VALUES
-- ============================================================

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
VALUES (
  '00000000-0000-0000-0000-000000080101',
  '00000000-0000-0000-0000-000000080010',
  '00000000-0000-0000-0000-000000080020',
  24.00,
  5.00,
  '5 × 24 ft Test 008',
  'Test 11 oz Material 008',
  11.00
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  1::bigint,
  'exactly one default-behavior Tarpaulin detail exists'
);

SELECT is(
  (
    SELECT area_sq_ft
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  120.00::numeric,
  'area is generated as width multiplied by height'
);

SELECT is(
  (
    SELECT perimeter_ft
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  58.00::numeric,
  'perimeter is generated as two multiplied by width plus height'
);

SELECT is(
  (
    SELECT is_provisional_snapshot
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  false,
  'provisional snapshot defaults to false'
);

SELECT ok(
  (
    SELECT created_at = now()
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT updated_at = now()
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080101'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- REVERSED ORIENTATION
-- ============================================================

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
VALUES (
  '00000000-0000-0000-0000-000000080102',
  '00000000-0000-0000-0000-000000080010',
  '00000000-0000-0000-0000-000000080020',
  5.00,
  24.00,
  '5 × 24 ft Test 008',
  'Test 11 oz Material 008',
  11.00
);

SELECT is(
  (
    SELECT area_sq_ft
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080102'
  ),
  120.00::numeric,
  'reversed orientation generates the same area'
);

SELECT is(
  (
    SELECT perimeter_ft
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080102'
  ),
  58.00::numeric,
  'reversed orientation generates the same perimeter'
);

-- ============================================================
-- ONE DETAIL PER SUBMISSION
-- ============================================================

SELECT throws_ok(
  $$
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
    VALUES (
      '00000000-0000-0000-0000-000000080101',
      '00000000-0000-0000-0000-000000080010',
      '00000000-0000-0000-0000-000000080020',
      24.00,
      5.00,
      'Duplicate Size Snapshot 008',
      'Duplicate Material Snapshot 008',
      11.00
    )
  $$,
  '23505',
  NULL::text,
  'one submission cannot have duplicate Tarpaulin details'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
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
    VALUES (
      '00000000-0000-0000-0000-000000089999',
      '00000000-0000-0000-0000-000000080010',
      '00000000-0000-0000-0000-000000080020',
      24.00,
      5.00,
      'Unknown Submission Size 008',
      'Test 11 oz Material 008',
      11.00
    )
  $$,
  '23503',
  NULL::text,
  'unknown submissions are rejected'
);

SELECT throws_ok(
  $$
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
    VALUES (
      '00000000-0000-0000-0000-000000080103',
      '00000000-0000-0000-0000-000000089998',
      '00000000-0000-0000-0000-000000080020',
      24.00,
      5.00,
      'Unknown Size 008',
      'Test 11 oz Material 008',
      11.00
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin sizes are rejected'
);

SELECT throws_ok(
  $$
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
    VALUES (
      '00000000-0000-0000-0000-000000080103',
      '00000000-0000-0000-0000-000000080010',
      '00000000-0000-0000-0000-000000089997',
      24.00,
      5.00,
      '5 × 24 ft Test 008',
      'Unknown Material 008',
      11.00
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin materials are rejected'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000080101'
  $$,
  '23503',
  NULL::text,
  'referenced submissions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_sizes
    WHERE id =
      '00000000-0000-0000-0000-000000080010'
  $$,
  '23503',
  NULL::text,
  'referenced Tarpaulin sizes cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_materials
    WHERE id =
      '00000000-0000-0000-0000-000000080020'
  $$,
  '23503',
  NULL::text,
  'referenced Tarpaulin materials cannot be deleted'
);

-- ============================================================
-- SNAPSHOT-SAFE UPDATED_AT BEHAVIOR
-- ============================================================

INSERT INTO public.submission_tarpaulin_details (
  submission_id,
  tarpaulin_size_id,
  tarpaulin_material_id,
  requested_width_ft,
  requested_height_ft,
  size_label_snapshot,
  material_name_snapshot,
  material_weight_oz_snapshot,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000080103',
  '00000000-0000-0000-0000-000000080010',
  '00000000-0000-0000-0000-000000080020',
  24.00,
  5.00,
  '5 × 24 ft Test 008',
  'Test 11 oz Material 008',
  11.00,
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080103'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.submission_tarpaulin_details
SET updated_at =
  '1999-01-01 00:00:00+00'
WHERE submission_id =
  '00000000-0000-0000-0000-000000080103';

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080103'
  ),
  'database trigger overrides a stale updated_at value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.submission_tarpaulin_details
    WHERE submission_id =
      '00000000-0000-0000-0000-000000080103'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;