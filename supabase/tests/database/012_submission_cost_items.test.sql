BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.submission_cost_items') IS NOT NULL,
  'submission_cost_items table exists'
);

SELECT ok(
  to_regclass('public.order_submissions') IS NOT NULL,
  'order_submissions dependency exists'
);

SELECT ok(
  to_regclass('public.file_page_analyses') IS NOT NULL,
  'file_page_analyses dependency exists'
);

SELECT ok(
  to_regtype('public.cost_item_type') IS NOT NULL,
  'cost_item_type enum exists'
);

-- ============================================================
-- FROZEN COST-ITEM ENUM CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      enum_record.enumlabel::text
      ORDER BY enum_record.enumsortorder
    )
    FROM pg_enum AS enum_record
    JOIN pg_type AS type_record
      ON type_record.oid = enum_record.enumtypid
    JOIN pg_namespace AS namespace_record
      ON namespace_record.oid =
        type_record.typnamespace
    WHERE namespace_record.nspname = 'public'
      AND type_record.typname = 'cost_item_type'
  ),
  ARRAY[
    'document_page',
    'book_binding_base',
    'book_binding_additional_pages',
    'book_binding_cover_surcharge',
    'photo_package',
    'photo_loose_print',
    'staple',
    'folder',
    'lamination',
    'tarpaulin_print',
    'tarpaulin_eyelets',
    'tarpaulin_hemming',
    'tarpaulin_layout_design'
  ]::text[],
  'cost_item_type contains exactly the approved labels in order'
);

-- ============================================================
-- COMPLETE 18-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_submission_cost_item_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  is_identity text NOT NULL,
  identity_generation text,
  is_generated text NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_submission_cost_item_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  is_identity,
  identity_generation,
  is_generated,
  numeric_precision,
  numeric_scale
)
VALUES
  (
    1,
    'id',
    'pg_catalog',
    'int8',
    'NO',
    false,
    'YES',
    'ALWAYS',
    'NEVER',
    64,
    0
  ),
  (
    2,
    'submission_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    3,
    'item_type',
    'public',
    'cost_item_type',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    4,
    'service_code',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    5,
    'file_page_analysis_id',
    'pg_catalog',
    'int8',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    64,
    0
  ),
  (
    6,
    'document_print_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    7,
    'book_binding_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    8,
    'photo_print_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    9,
    'finishing_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    10,
    'tarpaulin_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    11,
    'tarpaulin_addon_rate_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    12,
    'description',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    13,
    'quantity',
    'pg_catalog',
    'numeric',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER',
    14,
    4
  ),
  (
    14,
    'unit_amount',
    'pg_catalog',
    'numeric',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER',
    12,
    2
  ),
  (
    15,
    'line_amount',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'NO',
    NULL,
    'ALWAYS',
    12,
    2
  ),
  (
    16,
    'is_provisional_snapshot',
    'pg_catalog',
    'bool',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    17,
    'metadata',
    'pg_catalog',
    'jsonb',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    18,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
  ),
  18::bigint,
  'submission_cost_items has exactly 18 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
  ),
  ARRAY[
    'id',
    'submission_id',
    'item_type',
    'service_code',
    'file_page_analysis_id',
    'document_print_rate_id',
    'book_binding_rate_id',
    'photo_print_rate_id',
    'finishing_rate_id',
    'tarpaulin_rate_id',
    'tarpaulin_addon_rate_id',
    'description',
    'quantity',
    'unit_amount',
    'line_amount',
    'is_provisional_snapshot',
    'metadata',
    'created_at'
  ]::text[],
  'submission_cost_items has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_submission_cost_item_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name =
        'submission_cost_items'
      AND actual.ordinal_position =
        expected.ordinal_position
      AND actual.column_name =
        expected.column_name
    WHERE actual.udt_schema =
        expected.udt_schema
      AND actual.udt_name =
        expected.udt_name
      AND actual.is_nullable =
        expected.is_nullable
      AND (
        actual.column_default IS NOT NULL
      ) = expected.has_default
      AND actual.is_identity =
        expected.is_identity
      AND actual.identity_generation
        IS NOT DISTINCT FROM
          expected.identity_generation
      AND actual.is_generated =
        expected.is_generated
      AND actual.numeric_precision
        IS NOT DISTINCT FROM
          expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM
          expected.numeric_scale
  ),
  18::bigint,
  'all columns match type, nullability, defaults, identity, generation, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name IN (
        'updated_at',
        'order_id',
        'subtotal_amount',
        'finishing_amount',
        'addon_amount',
        'total_amount'
      )
  ),
  0::bigint,
  'cost items do not duplicate mutable timestamps or submission totals'
);

-- ============================================================
-- IDENTITY, DEFAULT, AND GENERATED-COLUMN CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT
      is_identity = 'YES'
      AND identity_generation = 'ALWAYS'
      AND column_default IS NULL
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'id'
  ),
  'id is GENERATED ALWAYS AS IDENTITY'
);

SELECT ok(
  (
    SELECT
      identity_start = '1'
      AND identity_increment = '1'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'id'
  ),
  'identity sequence starts at one and increments by one'
);

SELECT ok(
  (
    SELECT
      replace(column_default, '::numeric', '')::numeric =
        1.0000::numeric
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'quantity'
  ),
  'quantity defaults to 1.0000'
);

SELECT ok(
  (
    SELECT
      replace(column_default, '::numeric', '')::numeric =
        0.00::numeric
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'unit_amount'
  ),
  'unit_amount defaults to 0.00'
);

SELECT ok(
  (
    SELECT lower(column_default) = 'false'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name =
        'is_provisional_snapshot'
  ),
  'is_provisional_snapshot defaults to false'
);

SELECT ok(
  (
    SELECT
      position(
        '''{}'''
        IN column_default
      ) > 0
      AND position(
        'jsonb'
        IN lower(column_default)
      ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'metadata'
  ),
  'metadata defaults to an empty JSON object'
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
      AND table_name = 'submission_cost_items'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT
      is_generated = 'ALWAYS'
      AND generation_expression IS NOT NULL
      AND position(
        'round'
        IN lower(generation_expression)
      ) > 0
      AND position(
        'quantity'
        IN lower(generation_expression)
      ) > 0
      AND position(
        'unit_amount'
        IN lower(generation_expression)
      ) > 0
      AND position(
        '2'
        IN generation_expression
      ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_cost_items'
      AND column_name = 'line_amount'
  ),
  'line_amount is generated from rounded quantity multiplied by unit_amount'
);

-- ============================================================
-- EXACT PRIMARY KEY AND ABSENCE OF UNIQUE CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'submission_cost_items_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.submission_cost_items'::regclass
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

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_cost_items'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'submission_cost_items has no UNIQUE table constraint'
);

-- ============================================================
-- EXACT NINE FOREIGN KEYS
-- ============================================================

CREATE TEMP TABLE expected_submission_cost_item_fks (
  constraint_name text PRIMARY KEY,
  child_columns text[] NOT NULL,
  parent_table regclass NOT NULL,
  parent_columns text[] NOT NULL
) ON COMMIT DROP;

INSERT INTO expected_submission_cost_item_fks (
  constraint_name,
  child_columns,
  parent_table,
  parent_columns
)
VALUES
  (
    'submission_cost_items_submission_fkey',
    ARRAY['submission_id']::text[],
    'public.order_submissions'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_service_fkey',
    ARRAY['service_code']::text[],
    'public.services'::regclass,
    ARRAY['code']::text[]
  ),
  (
    'submission_cost_items_file_page_analysis_fkey',
    ARRAY['file_page_analysis_id']::text[],
    'public.file_page_analyses'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_document_print_rate_fkey',
    ARRAY['document_print_rate_id']::text[],
    'public.document_print_rates'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_book_binding_rate_fkey',
    ARRAY['book_binding_rate_id']::text[],
    'public.book_binding_rates'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_photo_print_rate_fkey',
    ARRAY['photo_print_rate_id']::text[],
    'public.photo_print_rates'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_finishing_rate_fkey',
    ARRAY['finishing_rate_id']::text[],
    'public.finishing_rates'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_tarpaulin_rate_fkey',
    ARRAY['tarpaulin_rate_id']::text[],
    'public.tarpaulin_rates'::regclass,
    ARRAY['id']::text[]
  ),
  (
    'submission_cost_items_tarpaulin_addon_rate_fkey',
    ARRAY['tarpaulin_addon_rate_id']::text[],
    'public.tarpaulin_addon_rates'::regclass,
    ARRAY['id']::text[]
  );

WITH actual_foreign_keys AS (
  SELECT
    constraint_record.conname,
    constraint_record.confrelid AS parent_table,
    constraint_record.confdeltype,
    ARRAY(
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
    ) AS child_columns,
    ARRAY(
      SELECT attribute_record.attname::text
      FROM unnest(
        constraint_record.confkey
      ) WITH ORDINALITY AS key_record(
        attnum,
        key_order
      )
      JOIN pg_attribute AS attribute_record
        ON attribute_record.attrelid =
          constraint_record.confrelid
        AND attribute_record.attnum =
          key_record.attnum
      ORDER BY key_record.key_order
    ) AS parent_columns
  FROM pg_constraint AS constraint_record
  WHERE constraint_record.conrelid =
      'public.submission_cost_items'::regclass
    AND constraint_record.contype = 'f'
)
SELECT is(
  (
    SELECT count(*)
    FROM expected_submission_cost_item_fks AS expected
    JOIN actual_foreign_keys AS actual
      ON actual.conname =
        expected.constraint_name
      AND actual.parent_table =
        expected.parent_table
      AND actual.confdeltype = 'r'
      AND actual.child_columns =
        expected.child_columns
      AND actual.parent_columns =
        expected.parent_columns
  ),
  9::bigint,
  'all nine foreign keys have exact names, columns, parents, and ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_cost_items'::regclass
      AND contype = 'f'
  ),
  9::bigint,
  'exactly nine foreign keys exist'
);

-- ============================================================
-- EXACT CHECK-CONSTRAINT CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      conname
      ORDER BY conname
    )::text[]
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_cost_items'::regclass
      AND contype = 'c'
  ),
  ARRAY[
    'submission_cost_items_description_check',
    'submission_cost_items_quantity_check',
    'submission_cost_items_unit_amount_check'
  ]::text[],
  'exactly the three approved CHECK constraints exist'
);

SELECT ok(
  (
    SELECT
      position(
        'quantity'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>'
        IN pg_get_constraintdef(oid)
      ) > 0
    FROM pg_constraint
    WHERE conname =
        'submission_cost_items_quantity_check'
      AND conrelid =
        'public.submission_cost_items'::regclass
  ),
  'quantity CHECK requires a positive value'
);

SELECT ok(
  (
    SELECT
      position(
        'unit_amount'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>='
        IN pg_get_constraintdef(oid)
      ) > 0
    FROM pg_constraint
    WHERE conname =
        'submission_cost_items_unit_amount_check'
      AND conrelid =
        'public.submission_cost_items'::regclass
  ),
  'unit_amount CHECK requires a nonnegative value'
);

SELECT ok(
  (
    SELECT
      position(
        'description'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '<>'
        IN pg_get_constraintdef(oid)
      ) > 0
    FROM pg_constraint
    WHERE conname =
        'submission_cost_items_description_check'
      AND conrelid =
        'public.submission_cost_items'::regclass
  ),
  'description CHECK rejects blank trimmed text'
);

-- ============================================================
-- EXACT INDEX CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_index AS index_record
    WHERE index_record.indrelid =
      'public.submission_cost_items'::regclass
  ),
  3::bigint,
  'exactly three indexes exist including the primary-key index'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'submission_cost_items_submission_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.submission_cost_items'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'submission_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'item_type'
  ),
  'submission lookup index is exactly submission_id and item_type'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'submission_cost_items_page_analysis_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.submission_cost_items'::regclass
      AND index_record.indisunique = false
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'file_page_analysis_id'
      AND index_record.indpred IS NOT NULL
      AND position(
        'file_page_analysis_id IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'page-analysis index is exact and partial'
);

-- ============================================================
-- NO USER-DEFINED TRIGGERS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid =
        'public.submission_cost_items'::regclass
      AND NOT tgisinternal
  ),
  0::bigint,
  'submission_cost_items has no user-defined trigger'
);

-- ============================================================
-- CONFLICT-SAFE PREREQUISITE FIXTURES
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
    10,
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
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000120001',
  'Cost Item Regression Branch 012',
  'Cost Item Regression Address 012',
  true
)
ON CONFLICT (id) DO NOTHING;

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
  '00000000-0000-0000-0000-000000120002',
  'authenticated',
  'authenticated',
  'swiftpress-cost-items-012@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000120002',
  'Cost Item Customer 012',
  'customer',
  true
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type
)
VALUES (
  '00000000-0000-0000-0000-000000120010',
  'bw_print',
  'minimum_text_012',
  'Minimum Text 012',
  'minimum_text'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.document_print_rates (
  id,
  service_code,
  coverage_tier_id,
  amount
)
VALUES (
  '00000000-0000-0000-0000-000000120011',
  'bw_print',
  '00000000-0000-0000-0000-000000120010',
  2.50
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.book_binding_rates (
  id,
  paper_size,
  base_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120012',
  'short',
  350.00
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  included_quantity,
  default_material
)
VALUES (
  '00000000-0000-0000-0000-000000120013',
  'package_012',
  'package',
  'Package 012',
  1,
  'glossy'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.photo_print_rates (
  id,
  photo_option_id,
  amount
)
VALUES (
  '00000000-0000-0000-0000-000000120014',
  '00000000-0000-0000-0000-000000120013',
  50.00
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis
)
VALUES
  (
    'staple',
    'Staple',
    'per_copy'
  ),
  (
    'folder',
    'Folder',
    'manual_quantity'
  ),
  (
    'lamination',
    'Lamination',
    'per_selected_piece'
  )
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.finishing_rates (
  id,
  finishing_code,
  amount
)
VALUES
  (
    '00000000-0000-0000-0000-000000120015',
    'staple',
    1.50
  ),
  (
    '00000000-0000-0000-0000-000000120016',
    'folder',
    0.00
  ),
  (
    '00000000-0000-0000-0000-000000120017',
    'lamination',
    1.23
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tarpaulin_sizes (
  id,
  code,
  short_side_ft,
  long_side_ft,
  display_label
)
VALUES (
  '00000000-0000-0000-0000-000000120018',
  '1x1_012',
  1.00,
  1.00,
  '1 × 1 ft Test 012'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tarpaulin_materials (
  id,
  code,
  display_name,
  weight_oz
)
VALUES (
  '00000000-0000-0000-0000-000000120019',
  '10oz_012',
  '10 oz Test Material 012',
  10.00
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tarpaulin_rates (
  id,
  tarpaulin_size_id,
  tarpaulin_material_id,
  amount
)
VALUES (
  '00000000-0000-0000-0000-000000120020',
  '00000000-0000-0000-0000-000000120018',
  '00000000-0000-0000-0000-000000120019',
  150.00
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tarpaulin_addon_options (
  code,
  display_name,
  charging_basis,
  is_default
)
VALUES (
  'layout_design',
  'Layout and Design',
  'per_submission',
  false
)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.tarpaulin_addon_rates (
  id,
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds
)
VALUES (
  '00000000-0000-0000-0000-000000120021',
  'layout_design',
  300.00,
  86400,
  172800
)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- REGISTERED SUBMISSIONS
-- ============================================================

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  paper_size,
  photo_option_id,
  photo_material,
  quantity,
  total_pages
)
VALUES
  (
    '00000000-0000-0000-0000-000000120101',
    '00000000-0000-0000-0000-000000120001',
    '00000000-0000-0000-0000-000000120002',
    'bw_print',
    'registered',
    'short',
    NULL,
    NULL,
    2,
    1
  ),
  (
    '00000000-0000-0000-0000-000000120102',
    '00000000-0000-0000-0000-000000120001',
    '00000000-0000-0000-0000-000000120002',
    'book_binding',
    'registered',
    'short',
    NULL,
    NULL,
    1,
    200
  ),
  (
    '00000000-0000-0000-0000-000000120103',
    '00000000-0000-0000-0000-000000120001',
    '00000000-0000-0000-0000-000000120002',
    'photo_print',
    'registered',
    NULL,
    '00000000-0000-0000-0000-000000120013',
    'glossy',
    1,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000120104',
    '00000000-0000-0000-0000-000000120001',
    '00000000-0000-0000-0000-000000120002',
    'tarpaulin_printing',
    'registered',
    NULL,
    NULL,
    NULL,
    2,
    NULL
  );

-- ============================================================
-- DOCUMENT ANALYSIS CHAIN
-- ============================================================

INSERT INTO public.order_files (
  id,
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path,
  page_count,
  validation_status
)
VALUES (
  '00000000-0000-0000-0000-000000120105',
  '00000000-0000-0000-0000-000000120101',
  1,
  'registered',
  'cost-item-test-012.pdf',
  'application/pdf',
  'pdf',
  1024,
  'registered-originals',
  'tests/012/cost-item-test-012.pdf',
  1,
  'valid'
);

INSERT INTO public.file_analyses (
  id,
  file_id,
  service_code,
  status,
  engine_version,
  total_pages,
  summary,
  started_at,
  completed_at
)
VALUES (
  '00000000-0000-0000-0000-000000120106',
  '00000000-0000-0000-0000-000000120105',
  'bw_print',
  'completed',
  'test-engine-012',
  1,
  '{"result":"valid"}'::jsonb,
  now() - interval '1 second',
  now()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  has_graphic,
  black_coverage_pct,
  analysis_payload
)
VALUES (
  '00000000-0000-0000-0000-000000120106',
  1,
  '00000000-0000-0000-0000-000000120010',
  'minimum_text_012',
  'Minimum Text 012',
  false,
  5.00,
  '{"classification":"minimum_text"}'::jsonb
);

-- ============================================================
-- VALID AUTHORITATIVE COST-ITEM SNAPSHOTS
-- ============================================================

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  file_page_analysis_id,
  document_print_rate_id,
  description,
  quantity,
  unit_amount,
  metadata
)
SELECT
  '00000000-0000-0000-0000-000000120101',
  'document_page',
  'bw_print',
  page_record.id,
  '00000000-0000-0000-0000-000000120011',
  'B&W minimum-text page',
  2.0000,
  2.50,
  '{"page_number":1}'::jsonb
FROM public.file_page_analyses AS page_record
WHERE page_record.file_analysis_id =
    '00000000-0000-0000-0000-000000120106'
  AND page_record.page_number = 1;

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  book_binding_rate_id,
  description,
  quantity,
  unit_amount,
  is_provisional_snapshot
)
VALUES (
  '00000000-0000-0000-0000-000000120102',
  'book_binding_base',
  'book_binding',
  '00000000-0000-0000-0000-000000120012',
  'Book Binding base charge',
  1.0000,
  350.00,
  true
);

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  photo_print_rate_id,
  description,
  quantity,
  unit_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120103',
  'photo_package',
  'photo_print',
  '00000000-0000-0000-0000-000000120014',
  'Photo package',
  1.0000,
  50.00
);

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  finishing_rate_id,
  description,
  quantity,
  unit_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120101',
  'staple',
  'bw_print',
  '00000000-0000-0000-0000-000000120015',
  'Staple finishing',
  3.0000,
  1.50
);

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  tarpaulin_rate_id,
  description,
  quantity,
  unit_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120104',
  'tarpaulin_print',
  'tarpaulin_printing',
  '00000000-0000-0000-0000-000000120020',
  '1 × 1 ft Tarpaulin print',
  2.0000,
  150.00
);

INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  tarpaulin_addon_rate_id,
  description,
  quantity,
  unit_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120104',
  'tarpaulin_layout_design',
  'tarpaulin_printing',
  '00000000-0000-0000-0000-000000120021',
  'Layout and design',
  1.0000,
  300.00
);

-- Uses defaults while retaining an appropriate pricing source.
INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  finishing_rate_id,
  description
)
VALUES (
  '00000000-0000-0000-0000-000000120101',
  'folder',
  'bw_print',
  '00000000-0000-0000-0000-000000120016',
  'Folder finishing default fixture'
);

-- Verifies two-decimal generated rounding.
INSERT INTO public.submission_cost_items (
  submission_id,
  item_type,
  service_code,
  finishing_rate_id,
  description,
  quantity,
  unit_amount
)
VALUES (
  '00000000-0000-0000-0000-000000120101',
  'lamination',
  'bw_print',
  '00000000-0000-0000-0000-000000120017',
  'Lamination rounding fixture',
  2.5000,
  1.23
);

-- ============================================================
-- GENERATED AND SNAPSHOT BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      'B&W minimum-text page'
  ),
  5.00::numeric,
  'document-page line amount is generated correctly'
);

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      'Book Binding base charge'
  ),
  350.00::numeric,
  'Book Binding line amount is generated correctly'
);

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      'Staple finishing'
  ),
  4.50::numeric,
  'finishing line amount is generated correctly'
);

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      '1 × 1 ft Tarpaulin print'
  ),
  300.00::numeric,
  'Tarpaulin line amount is generated correctly'
);

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      'Lamination rounding fixture'
  ),
  3.08::numeric,
  'generated line amount rounds to two decimal places'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  'id receives an identity value'
);

SELECT is(
  (
    SELECT quantity
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  1.0000::numeric,
  'quantity defaults to 1.0000'
);

SELECT is(
  (
    SELECT unit_amount
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  0.00::numeric,
  'unit_amount defaults to 0.00'
);

SELECT is(
  (
    SELECT line_amount
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  0.00::numeric,
  'generated default line amount is zero'
);

SELECT is(
  (
    SELECT is_provisional_snapshot
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  false,
  'provisional snapshot defaults to false'
);

SELECT is(
  (
    SELECT metadata
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  '{}'::jsonb,
  'metadata defaults to an empty JSON object'
);

SELECT ok(
  (
    SELECT created_at IS NOT NULL
    FROM public.submission_cost_items
    WHERE description =
      'Folder finishing default fixture'
  ),
  'created_at receives a timestamp'
);

SELECT is(
  (
    SELECT is_provisional_snapshot
    FROM public.submission_cost_items
    WHERE description =
      'Book Binding base charge'
  ),
  true,
  'explicit provisional pricing state is preserved'
);

-- ============================================================
-- LOCAL CHECK-CONSTRAINT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description,
      quantity,
      unit_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      'Zero quantity',
      0,
      0
    )
  $$,
  '23514',
  NULL::text,
  'quantity rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description,
      quantity,
      unit_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      'Negative quantity',
      -1,
      0
    )
  $$,
  '23514',
  NULL::text,
  'quantity rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description,
      quantity,
      unit_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      'Negative unit amount',
      1,
      -0.01
    )
  $$,
  '23514',
  NULL::text,
  'unit_amount rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      ''
    )
  $$,
  '23514',
  NULL::text,
  'description rejects an empty value'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      '   '
    )
  $$,
  '23514',
  NULL::text,
  'description rejects whitespace-only text'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'folder',
      'bw_print',
      '00000000-0000-0000-0000-000000120016',
      'Unknown submission'
    )
  $$,
  '23503',
  NULL::text,
  'unknown submission is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'unknown_service',
      '00000000-0000-0000-0000-000000120016',
      'Unknown service'
    )
  $$,
  '23503',
  NULL::text,
  'unknown service is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      file_page_analysis_id,
      document_print_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'document_page',
      'bw_print',
      9223372036854775807,
      '00000000-0000-0000-0000-000000120011',
      'Unknown page analysis'
    )
  $$,
  '23503',
  NULL::text,
  'unknown page analysis is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      file_page_analysis_id,
      document_print_rate_id,
      description
    )
    SELECT
      '00000000-0000-0000-0000-000000120101',
      'document_page',
      'bw_print',
      page_record.id,
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown document rate'
    FROM public.file_page_analyses AS page_record
    WHERE page_record.file_analysis_id =
      '00000000-0000-0000-0000-000000120106'
  $$,
  '23503',
  NULL::text,
  'unknown document rate is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      book_binding_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120102',
      'book_binding_base',
      'book_binding',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown binding rate'
    )
  $$,
  '23503',
  NULL::text,
  'unknown Book Binding rate is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      photo_print_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120103',
      'photo_package',
      'photo_print',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown photo rate'
    )
  $$,
  '23503',
  NULL::text,
  'unknown Photo Print rate is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      finishing_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120101',
      'folder',
      'bw_print',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown finishing rate'
    )
  $$,
  '23503',
  NULL::text,
  'unknown finishing rate is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      tarpaulin_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120104',
      'tarpaulin_print',
      'tarpaulin_printing',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown Tarpaulin rate'
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin rate is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_cost_items (
      submission_id,
      item_type,
      service_code,
      tarpaulin_addon_rate_id,
      description
    )
    VALUES (
      '00000000-0000-0000-0000-000000120104',
      'tarpaulin_layout_design',
      'tarpaulin_printing',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'Unknown Tarpaulin add-on rate'
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin add-on rate is rejected'
);

-- ============================================================
-- ON DELETE RESTRICT BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000120103'
  $$,
  '23503',
  NULL::text,
  'a submission referenced by a cost item cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.document_print_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120011'
  $$,
  '23503',
  NULL::text,
  'a referenced document rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.book_binding_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120012'
  $$,
  '23503',
  NULL::text,
  'a referenced Book Binding rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.photo_print_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120014'
  $$,
  '23503',
  NULL::text,
  'a referenced Photo Print rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.finishing_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120015'
  $$,
  '23503',
  NULL::text,
  'a referenced finishing rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120020'
  $$,
  '23503',
  NULL::text,
  'a referenced Tarpaulin rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_addon_rates
    WHERE id =
      '00000000-0000-0000-0000-000000120021'
  $$,
  '23503',
  NULL::text,
  'a referenced Tarpaulin add-on rate cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.file_page_analyses
    WHERE file_analysis_id =
      '00000000-0000-0000-0000-000000120106'
      AND page_number = 1
  $$,
  '23503',
  NULL::text,
  'a page analysis referenced by a cost item cannot be deleted'
);

-- ============================================================
-- CURRENT RLS STATE
-- ============================================================

SELECT ok(
  (
    SELECT
      relrowsecurity = false
      AND relforcerowsecurity = false
    FROM pg_class
    WHERE oid =
      'public.submission_cost_items'::regclass
  ),
  'RLS remains deferred for submission_cost_items'
);

-- ============================================================
-- APPLICATION TABLE COUNT
-- ============================================================

WITH approved_tables(table_name) AS (
  SELECT unnest(
    ARRAY[
      'profiles',
      'branches',
      'shop_settings',
      'services',
      'coverage_tiers',
      'photo_print_options',
      'finishing_options',
      'inventory_items',
      'document_print_rates',
      'book_binding_rates',
      'photo_print_rates',
      'finishing_rates',
      'tarpaulin_settings',
      'tarpaulin_sizes',
      'tarpaulin_materials',
      'tarpaulin_rates',
      'tarpaulin_addon_options',
      'tarpaulin_addon_rates',
      'etc_baselines',
      'guest_sessions',
      'order_submissions',
      'orders',
      'order_files',
      'submission_finishing_items',
      'submission_tarpaulin_details',
      'submission_tarpaulin_addons',
      'file_analyses',
      'file_page_analyses',
      'submission_cost_items',
      'payments',
      'queue_entries',
      'order_estimates',
      'order_status_history',
      'claim_tokens',
      'release_records',
      'notifications',
      'push_subscriptions',
      'branch_inventory',
      'inventory_usage_rules',
      'inventory_transactions'
    ]
  )
)
SELECT is(
  (
    SELECT count(*)
    FROM approved_tables
    WHERE to_regclass(
      format('public.%I', table_name)
    ) IS NOT NULL
  ),
  29::bigint,
  '29 of 40 application tables exist'
);

SELECT * FROM finish();

ROLLBACK;