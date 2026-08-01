BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND ENUM EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.queue_entries') IS NOT NULL,
  'queue_entries table exists'
);

SELECT ok(
  to_regclass('public.orders') IS NOT NULL,
  'orders dependency exists'
);

SELECT ok(
  to_regclass('public.branches') IS NOT NULL,
  'branches dependency exists'
);

SELECT ok(
  to_regtype('public.queue_lane') IS NOT NULL,
  'queue_lane enum exists'
);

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
      ON namespace_record.oid = type_record.typnamespace
    WHERE namespace_record.nspname = 'public'
      AND type_record.typname = 'queue_lane'
  ),
  ARRAY[
    'standard',
    'tarpaulin'
  ]::text[],
  'queue_lane contains exactly the approved labels'
);

-- ============================================================
-- EXACT 10-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_queue_entry_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  is_identity text NOT NULL,
  is_generated text NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_queue_entry_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  is_identity,
  is_generated,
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
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    2,
    'order_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    3,
    'branch_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    4,
    'queue_lane',
    'public',
    'queue_lane',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    5,
    'position',
    'pg_catalog',
    'int4',
    'NO',
    false,
    'NO',
    'NEVER',
    32,
    0
  ),
  (
    6,
    'enqueued_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    7,
    'removed_at',
    'pg_catalog',
    'timestamptz',
    'YES',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    8,
    'removal_reason',
    'pg_catalog',
    'text',
    'YES',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    9,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    10,
    'updated_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
  ),
  10::bigint,
  'queue_entries has exactly 10 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
  ),
  ARRAY[
    'id',
    'order_id',
    'branch_id',
    'queue_lane',
    'position',
    'enqueued_at',
    'removed_at',
    'removal_reason',
    'created_at',
    'updated_at'
  ]::text[],
  'queue_entries has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_queue_entry_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'queue_entries'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (
        actual.column_default IS NOT NULL
      ) = expected.has_default
      AND actual.is_identity = expected.is_identity
      AND actual.is_generated = expected.is_generated
      AND actual.numeric_precision
        IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM expected.numeric_scale
  ),
  10::bigint,
  'all queue-entry columns match the approved type, nullability, default, identity, generation, and numeric contract'
);

-- ============================================================
-- DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT position(
      'gen_random_uuid()'
      IN lower(column_default)
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
      AND column_name = 'id'
  ),
  'id defaults to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(
        replace(
          column_default,
          'pg_catalog.',
          ''
        )
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
      AND column_name = 'enqueued_at'
  ),
  'enqueued_at defaults to now()'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(
        replace(
          column_default,
          'pg_catalog.',
          ''
        )
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(
        replace(
          column_default,
          'pg_catalog.',
          ''
        )
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'queue_entries'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- REQUIRED PRIMARY KEY AND UNIQUE ORDER CONSTRAINT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'queue_entries_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid = 'public.queue_entries'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(
          constraint_record.conkey
        ) WITH ORDINALITY AS key_record(
          attnum,
          key_order
        )
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid = constraint_record.conrelid
          AND attribute_record.attnum = key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['id']::text[]
  ),
  'primary key is exactly id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'queue_entries_order_id_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid = 'public.queue_entries'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(
          constraint_record.conkey
        ) WITH ORDINALITY AS key_record(
          attnum,
          key_order
        )
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid = constraint_record.conrelid
          AND attribute_record.attnum = key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['order_id']::text[]
  ),
  'order_id has the required UNIQUE constraint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.queue_entries'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'queue_entries has exactly one UNIQUE table constraint'
);

-- ============================================================
-- REQUIRED FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW queue_entry_fk_catalog AS
SELECT
  constraint_record.conname,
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
      ON child_attribute.attrelid = constraint_record.conrelid
      AND child_attribute.attnum = child_key.attnum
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
      ON parent_attribute.attrelid = constraint_record.confrelid
      AND parent_attribute.attnum = parent_key.attnum
    ORDER BY parent_key.key_order
  ) AS parent_columns
FROM pg_constraint AS constraint_record
WHERE constraint_record.conrelid = 'public.queue_entries'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM queue_entry_fk_catalog
    WHERE conname = 'queue_entries_order_fkey'
      AND confrelid = 'public.orders'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['order_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'order foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM queue_entry_fk_catalog
    WHERE conname = 'queue_entries_branch_fkey'
      AND confrelid = 'public.branches'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['branch_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'branch foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.queue_entries'::regclass
      AND contype = 'f'
  ),
  2::bigint,
  'queue_entries has exactly two foreign keys'
);

-- ============================================================
-- REQUIRED POSITION CHECK
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.queue_entries'::regclass
      AND conname = 'queue_entries_position_check'
      AND contype = 'c'
      AND position(
        'position'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'position CHECK requires a positive value'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.queue_entries'::regclass
      AND contype = 'c'
  ),
  1::bigint,
  'queue_entries has exactly one CHECK constraint'
);

-- ============================================================
-- REQUIRED ACTIVE-QUEUE INDEXES
-- Later approved indexes are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.queue_entries'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'queue_active_branch_lane_position_uidx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 3
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'branch_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'queue_lane'
      AND pg_get_indexdef(
        index_record.indexrelid,
        3,
        true
      ) IN (
        'position',
        '"position"'
      )
      AND index_record.indpred IS NOT NULL
      AND position(
        'removed_at is null'
        IN lower(
          pg_get_expr(
            index_record.indpred,
            index_record.indrelid
          )
        )
      ) > 0
  ),
  'active queue-position unique index is exact, valid, ready, live, and partial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.queue_entries'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'queue_entries_branch_lane_active_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 3
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'branch_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'queue_lane'
      AND pg_get_indexdef(
        index_record.indexrelid,
        3,
        true
      ) IN (
        'position',
        '"position"'
      )
      AND index_record.indpred IS NOT NULL
      AND position(
        'removed_at is null'
        IN lower(
          pg_get_expr(
            index_record.indpred,
            index_record.indrelid
          )
        )
      ) > 0
  ),
  'active branch-and-lane lookup index is exact, valid, ready, live, and partial'
);

-- ============================================================
-- REQUIRED UPDATED_AT TRIGGER
-- Later approved queue-protection triggers are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.queue_entries'::regclass
      AND NOT trigger_record.tgisinternal
      AND trigger_record.tgname = 'set_queue_entries_updated_at'
      AND trigger_record.tgfoid = 'public.set_updated_at()'::regprocedure
      AND trigger_record.tgtype = 19
      AND trigger_record.tgenabled = 'O'
  ),
  'queue_entries updated_at trigger is enabled as a row-level BEFORE UPDATE trigger using public.set_updated_at()'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid = 'public.queue_entries'::regclass
      AND NOT tgisinternal
      AND tgname = 'set_queue_entries_updated_at'
  ),
  1::bigint,
  'exactly one required queue_entries updated_at trigger exists'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Later migrations must add protected workflow and mutation
-- controls to these tables.
--
-- User-defined triggers are disabled only inside this rolled-
-- back test transaction so this migration-level regression test
-- can continue validating its stable constraints and indexes.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- ROLLBACK restores the original trigger states.
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.profiles
  DISABLE TRIGGER USER;

ALTER TABLE public.services
  DISABLE TRIGGER USER;

ALTER TABLE public.order_submissions
  DISABLE TRIGGER USER;

ALTER TABLE public.orders
  DISABLE TRIGGER USER;

ALTER TABLE public.queue_entries
  DISABLE TRIGGER USER;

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

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE
      (
        code = 'bw_print'
        AND allows_registered_orders = true
        AND allows_walk_in_orders = true
        AND queue_lane = 'standard'
        AND estimate_mode = 'queue_based'
      )
      OR
      (
        code = 'tarpaulin_printing'
        AND allows_registered_orders = true
        AND allows_walk_in_orders = false
        AND queue_lane = 'tarpaulin'
        AND estimate_mode = 'production_window'
      )
  ),
  2::bigint,
  'service prerequisites preserve the approved queue-lane contracts'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000140001',
    'Queue Regression Branch A 014',
    'Queue Regression Address A 014',
    true
  ),
  (
    '00000000-0000-0000-0000-000000140002',
    'Queue Regression Branch B 014',
    'Queue Regression Address B 014',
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
  '00000000-0000-0000-0000-000000140003',
  'authenticated',
  'authenticated',
  'swiftpress-queue-test-014@example.invalid',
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
  '00000000-0000-0000-0000-000000140003',
  'Queue Regression Customer 014',
  'customer',
  true
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  paper_size,
  quantity,
  total_pages,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount,
  calculation_snapshot,
  branch_locked_at,
  configuration_locked_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000140101',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    10.00,
    0.00,
    0.00,
    10.00,
    '{"source":"queue_test_014","sequence":1}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140102',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    20.00,
    0.00,
    0.00,
    20.00,
    '{"source":"queue_test_014","sequence":2}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140103',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'tarpaulin_printing',
    'registered',
    'converted',
    NULL,
    1,
    NULL,
    150.00,
    0.00,
    0.00,
    150.00,
    '{"source":"queue_test_014","sequence":3}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140104',
    '00000000-0000-0000-0000-000000140002',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    30.00,
    0.00,
    0.00,
    30.00,
    '{"source":"queue_test_014","sequence":4}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140105',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    40.00,
    0.00,
    0.00,
    40.00,
    '{"source":"queue_test_014","sequence":5}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140106',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    50.00,
    0.00,
    0.00,
    50.00,
    '{"source":"queue_test_014","sequence":6}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140107',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'converted',
    'a4',
    1,
    1,
    60.00,
    0.00,
    0.00,
    60.00,
    '{"source":"queue_test_014","sequence":7}'::jsonb,
    now(),
    now()
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.orders (
  id,
  order_reference,
  submission_id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  queue_lane,
  quantity,
  paper_size,
  total_pages,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  pricing_snapshot,
  confirmed_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000140201',
    'QUEUE-ORDER-014-001',
    '00000000-0000-0000-0000-000000140101',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    10.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":1}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140202',
    'QUEUE-ORDER-014-002',
    '00000000-0000-0000-0000-000000140102',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    20.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":2}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140203',
    'QUEUE-ORDER-014-003',
    '00000000-0000-0000-0000-000000140103',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'tarpaulin_printing',
    'registered',
    'confirmed',
    'tarpaulin',
    1,
    NULL,
    NULL,
    150.00,
    'Queue Regression Customer 014',
    'Tarpaulin Printing',
    '{"source":"queue_test_014","sequence":3}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140204',
    'QUEUE-ORDER-014-004',
    '00000000-0000-0000-0000-000000140104',
    '00000000-0000-0000-0000-000000140002',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    30.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":4}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140205',
    'QUEUE-ORDER-014-005',
    '00000000-0000-0000-0000-000000140105',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    40.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":5}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140206',
    'QUEUE-ORDER-014-006',
    '00000000-0000-0000-0000-000000140106',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    50.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":6}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000140207',
    'QUEUE-ORDER-014-007',
    '00000000-0000-0000-0000-000000140107',
    '00000000-0000-0000-0000-000000140001',
    '00000000-0000-0000-0000-000000140003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    60.00,
    'Queue Regression Customer 014',
    'B&W Print',
    '{"source":"queue_test_014","sequence":7}'::jsonb,
    now()
  )
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- VALID ACTIVE AND HISTORICAL QUEUE ENTRIES
-- ============================================================

INSERT INTO public.queue_entries (
  id,
  order_id,
  branch_id,
  queue_lane,
  position
)
VALUES
  (
    '00000000-0000-0000-0000-000000140301',
    '00000000-0000-0000-0000-000000140201',
    '00000000-0000-0000-0000-000000140001',
    'standard',
    1
  ),
  (
    '00000000-0000-0000-0000-000000140302',
    '00000000-0000-0000-0000-000000140202',
    '00000000-0000-0000-0000-000000140001',
    'standard',
    2
  ),
  (
    '00000000-0000-0000-0000-000000140303',
    '00000000-0000-0000-0000-000000140203',
    '00000000-0000-0000-0000-000000140001',
    'tarpaulin',
    1
  ),
  (
    '00000000-0000-0000-0000-000000140304',
    '00000000-0000-0000-0000-000000140204',
    '00000000-0000-0000-0000-000000140002',
    'standard',
    1
  );

INSERT INTO public.queue_entries (
  id,
  order_id,
  branch_id,
  queue_lane,
  position,
  removed_at,
  removal_reason
)
VALUES (
  '00000000-0000-0000-0000-000000140305',
  '00000000-0000-0000-0000-000000140205',
  '00000000-0000-0000-0000-000000140001',
  'standard',
  1,
  now(),
  'processing_started'
);

INSERT INTO public.queue_entries (
  id,
  order_id,
  branch_id,
  queue_lane,
  position
)
VALUES (
  '00000000-0000-0000-0000-000000140306',
  '00000000-0000-0000-0000-000000140206',
  '00000000-0000-0000-0000-000000140001',
  'standard',
  3
);

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.queue_entries
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000140201',
      '00000000-0000-0000-0000-000000140202',
      '00000000-0000-0000-0000-000000140203',
      '00000000-0000-0000-0000-000000140204',
      '00000000-0000-0000-0000-000000140205',
      '00000000-0000-0000-0000-000000140206'
    )
  ),
  6::bigint,
  'all valid active and historical queue fixtures are stored'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
      AND enqueued_at IS NOT NULL
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
      AND removed_at IS NULL
      AND removal_reason IS NULL
    FROM public.queue_entries
    WHERE order_id = '00000000-0000-0000-0000-000000140206'
  ),
  'queue-entry defaults are database generated'
);

SELECT is(
  (
    SELECT array_agg(
      position
      ORDER BY position
    )
    FROM public.queue_entries
    WHERE branch_id = '00000000-0000-0000-0000-000000140001'
      AND queue_lane = 'standard'
      AND removed_at IS NULL
  ),
  ARRAY[1, 2, 3]::integer[],
  'active Standard positions are stored independently and in order'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.queue_entries
    WHERE branch_id = '00000000-0000-0000-0000-000000140001'
      AND position = 1
      AND removed_at IS NULL
  ),
  2::bigint,
  'the same active position is allowed in different queue lanes'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.queue_entries
    WHERE queue_lane = 'standard'
      AND position = 1
      AND removed_at IS NULL
  ),
  2::bigint,
  'the same active Standard position is allowed in different branches'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.queue_entries
    WHERE branch_id = '00000000-0000-0000-0000-000000140001'
      AND queue_lane = 'standard'
      AND position = 1
  ),
  2::bigint,
  'a removed historical entry may retain a position reused by an active entry'
);

SELECT ok(
  (
    SELECT removed_at IS NOT NULL
      AND removal_reason = 'processing_started'
    FROM public.queue_entries
    WHERE order_id = '00000000-0000-0000-0000-000000140205'
  ),
  'historical removal timestamp and reason are preserved'
);

-- ============================================================
-- POSITION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      '00000000-0000-0000-0000-000000140207',
      '00000000-0000-0000-0000-000000140001',
      'standard',
      0
    )
  $$,
  '23514',
  NULL::text,
  'position rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      '00000000-0000-0000-0000-000000140207',
      '00000000-0000-0000-0000-000000140001',
      'standard',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'position rejects negative values'
);

-- ============================================================
-- DUPLICATE-PROTECTION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      '00000000-0000-0000-0000-000000140205',
      '00000000-0000-0000-0000-000000140001',
      'standard',
      4
    )
  $$,
  '23505',
  NULL::text,
  'an order cannot receive a second queue-entry row after removal'
);

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      '00000000-0000-0000-0000-000000140207',
      '00000000-0000-0000-0000-000000140001',
      'standard',
      1
    )
  $$,
  '23505',
  NULL::text,
  'an active branch-and-lane position cannot be duplicated'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      '00000000-0000-0000-0000-000000140001',
      'standard',
      4
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.queue_entries (
      order_id,
      branch_id,
      queue_lane,
      position
    )
    VALUES (
      '00000000-0000-0000-0000-000000140207',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'standard',
      4
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch is rejected'
);

-- ============================================================
-- DELETE RESTRICTION
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id = '00000000-0000-0000-0000-000000140202'
  $$,
  '23503',
  NULL::text,
  'an order referenced by a queue entry cannot be deleted'
);

-- ============================================================
-- UPDATED_AT BEHAVIOR
--
-- Re-enable only the required timestamp trigger. Any later
-- queue-protection triggers remain disabled for this durable
-- migration-level regression test.
-- ============================================================

INSERT INTO public.queue_entries (
  id,
  order_id,
  branch_id,
  queue_lane,
  position,
  enqueued_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000140307',
  '00000000-0000-0000-0000-000000140207',
  '00000000-0000-0000-0000-000000140001',
  'standard',
  4,
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

ALTER TABLE public.queue_entries
  ENABLE TRIGGER set_queue_entries_updated_at;

SELECT is(
  (
    SELECT updated_at
    FROM public.queue_entries
    WHERE order_id = '00000000-0000-0000-0000-000000140207'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.queue_entries
SET updated_at = '1999-01-01 00:00:00+00'
WHERE order_id = '00000000-0000-0000-0000-000000140207';

SELECT ok(
  (
    SELECT updated_at <> '1999-01-01 00:00:00+00'::timestamptz
    FROM public.queue_entries
    WHERE order_id = '00000000-0000-0000-0000-000000140207'
  ),
  'updated_at trigger overrides a stale caller-supplied value'
);

SELECT ok(
  (
    SELECT updated_at > '2000-01-01 00:00:00+00'::timestamptz
    FROM public.queue_entries
    WHERE order_id = '00000000-0000-0000-0000-000000140207'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;