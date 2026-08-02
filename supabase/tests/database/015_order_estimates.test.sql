BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND ENUM EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.order_estimates') IS NOT NULL,
  'order_estimates table exists'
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

SELECT ok(
  to_regtype('public.estimate_mode') IS NOT NULL,
  'estimate_mode enum exists'
);

SELECT ok(
  to_regtype('public.estimate_status') IS NOT NULL,
  'estimate_status enum exists'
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
      AND type_record.typname = 'estimate_mode'
  ),
  ARRAY[
    'queue_based',
    'production_window'
  ]::text[],
  'estimate_mode contains exactly the approved labels'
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
      AND type_record.typname = 'estimate_status'
  ),
  ARRAY[
    'available',
    'unavailable'
  ]::text[],
  'estimate_status contains exactly the approved labels'
);

-- ============================================================
-- EXACT 14-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_order_estimate_columns (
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

INSERT INTO expected_order_estimate_columns (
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
    2,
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
    3,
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
    4,
    'calculation_mode',
    'public',
    'estimate_mode',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    5,
    'status',
    'public',
    'estimate_status',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    6,
    'queue_wait_seconds',
    'pg_catalog',
    'int4',
    'NO',
    true,
    'NO',
    'NEVER',
    32,
    0
  ),
  (
    7,
    'job_duration_seconds',
    'pg_catalog',
    'int4',
    'NO',
    true,
    'NO',
    'NEVER',
    32,
    0
  ),
  (
    8,
    'earliest_ready_at',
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
    9,
    'latest_ready_at',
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
    10,
    'unavailable_reason',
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
    11,
    'calculation_snapshot',
    'pg_catalog',
    'jsonb',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    12,
    'calculated_at',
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
    13,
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
    14,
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
      AND table_name = 'order_estimates'
  ),
  14::bigint,
  'order_estimates has exactly 14 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_estimates'
  ),
  ARRAY[
    'order_id',
    'branch_id',
    'queue_lane',
    'calculation_mode',
    'status',
    'queue_wait_seconds',
    'job_duration_seconds',
    'earliest_ready_at',
    'latest_ready_at',
    'unavailable_reason',
    'calculation_snapshot',
    'calculated_at',
    'created_at',
    'updated_at'
  ]::text[],
  'order_estimates has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_order_estimate_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'order_estimates'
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
  14::bigint,
  'all order-estimate columns match the approved type, nullability, default, identity, generation, and numeric contract'
);

-- ============================================================
-- DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT position(
      '''available'''
      IN lower(column_default)
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_estimates'
      AND column_name = 'status'
  ),
  'status defaults to available'
);

SELECT ok(
  (
    SELECT column_default::integer = 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_estimates'
      AND column_name = 'queue_wait_seconds'
  ),
  'queue_wait_seconds defaults to zero'
);

SELECT ok(
  (
    SELECT column_default::integer = 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_estimates'
      AND column_name = 'job_duration_seconds'
  ),
  'job_duration_seconds defaults to zero'
);

SELECT ok(
  (
    SELECT position(
      '''{}'''
      IN column_default
    ) > 0
      AND position(
        'jsonb'
        IN lower(column_default)
      ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_estimates'
      AND column_name = 'calculation_snapshot'
  ),
  'calculation_snapshot defaults to an empty JSON object'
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
      AND table_name = 'order_estimates'
      AND column_name = 'calculated_at'
  ),
  'calculated_at defaults to now()'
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
      AND table_name = 'order_estimates'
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
      AND table_name = 'order_estimates'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- REQUIRED PRIMARY KEY AND FOREIGN KEYS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'order_estimates_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.order_estimates'::regclass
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
      ) = ARRAY['order_id']::text[]
  ),
  'primary key is exactly order_id'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'order_estimates has exactly one primary key'
);

CREATE TEMP VIEW order_estimate_fk_catalog AS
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
WHERE constraint_record.conrelid =
    'public.order_estimates'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_estimate_fk_catalog
    WHERE conname =
        'order_estimates_order_fkey'
      AND confrelid =
        'public.orders'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['order_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'order foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_estimate_fk_catalog
    WHERE conname =
        'order_estimates_branch_fkey'
      AND confrelid =
        'public.branches'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['branch_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'branch foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND contype = 'f'
  ),
  2::bigint,
  'order_estimates has exactly two foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'order_estimates has no separate UNIQUE table constraint'
);

-- ============================================================
-- REQUIRED CHECK CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND conname =
        'order_estimates_queue_wait_seconds_check'
      AND contype = 'c'
      AND position(
        'queue_wait_seconds'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>='
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'queue_wait_seconds CHECK requires a nonnegative value'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND conname =
        'order_estimates_job_duration_seconds_check'
      AND contype = 'c'
      AND position(
        'job_duration_seconds'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>='
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'job_duration_seconds CHECK requires a nonnegative value'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND conname =
        'order_estimates_ready_window_check'
      AND contype = 'c'
      AND position(
        'latest_ready_at'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        'earliest_ready_at'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        '>='
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'ready-window CHECK requires latest_ready_at to be no earlier than earliest_ready_at'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND conname =
        'order_estimates_status_fields_check'
      AND contype = 'c'
      AND position(
        'available'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        'unavailable'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        'earliest_ready_at'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        'latest_ready_at'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
      AND position(
        'unavailable_reason'
        IN lower(
          pg_get_constraintdef(oid)
        )
      ) > 0
  ),
  'status-field CHECK enforces available and unavailable field contracts'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND contype = 'c'
  ),
  4::bigint,
  'order_estimates has exactly four CHECK constraints'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_estimates'::regclass
      AND conname =
        'order_estimates_lane_mode_check'
  ),
  'no unapproved lane-mode CHECK constraint exists'
);

-- ============================================================
-- REQUIRED INDEXES
-- Later approved indexes are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid =
        index_class.relam
    WHERE index_record.indrelid =
        'public.order_estimates'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'order_estimates_branch_lane_idx'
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
      ) = 'status'
      AND index_record.indpred IS NULL
  ),
  'branch-lane-status index is exact, valid, ready, and live'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid =
        index_class.relam
    WHERE index_record.indrelid =
        'public.order_estimates'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'order_estimates_earliest_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'earliest_ready_at'
      AND index_record.indpred IS NOT NULL
      AND position(
        'status = ''available''::estimate_status'
        IN lower(
          pg_get_expr(
            index_record.indpred,
            index_record.indrelid
          )
        )
      ) > 0
  ),
  'available earliest-ready index is exact, valid, ready, live, and partial'
);

-- ============================================================
-- REQUIRED UPDATED_AT TRIGGER
-- Later approved estimate-protection triggers are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.order_estimates'::regclass
      AND NOT trigger_record.tgisinternal
      AND trigger_record.tgname =
        'set_order_estimates_updated_at'
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
      AND trigger_record.tgtype = 19
      AND trigger_record.tgenabled = 'O'
  ),
  'order_estimates updated_at trigger is enabled as a row-level BEFORE UPDATE trigger'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid =
        'public.order_estimates'::regclass
      AND NOT tgisinternal
      AND tgname =
        'set_order_estimates_updated_at'
  ),
  1::bigint,
  'exactly one required order_estimates updated_at trigger exists'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Later migrations must add protected estimate workflows and
-- direct-mutation controls.
--
-- User-defined triggers are disabled only inside this rolled-
-- back transaction so the permanent structural test remains
-- usable after those later controls are implemented.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- Before the behavior check, only the required updated_at
-- trigger is re-enabled.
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

ALTER TABLE public.order_estimates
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
  'service prerequisites preserve the approved estimate-mode contracts'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000150001',
    'Estimate Regression Branch A 015',
    'Estimate Regression Address A 015',
    true
  ),
  (
    '00000000-0000-0000-0000-000000150002',
    'Estimate Regression Branch B 015',
    'Estimate Regression Address B 015',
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
  '00000000-0000-0000-0000-000000150003',
  'authenticated',
  'authenticated',
  'swiftpress-estimate-test-015@example.invalid',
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
  '00000000-0000-0000-0000-000000150003',
  'Estimate Regression Customer 015',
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
    '00000000-0000-0000-0000-000000150101',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":1}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150102',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":2}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150103',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":3}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150104',
    '00000000-0000-0000-0000-000000150002',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":4}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150105',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":5}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150106',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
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
    '{"source":"estimate_test_015","sequence":6}'::jsonb,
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
    '00000000-0000-0000-0000-000000150201',
    'ESTIMATE-ORDER-015-001',
    '00000000-0000-0000-0000-000000150101',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    10.00,
    'Estimate Regression Customer 015',
    'B&W Print',
    '{"source":"estimate_test_015","sequence":1}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150202',
    'ESTIMATE-ORDER-015-002',
    '00000000-0000-0000-0000-000000150102',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    20.00,
    'Estimate Regression Customer 015',
    'B&W Print',
    '{"source":"estimate_test_015","sequence":2}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150203',
    'ESTIMATE-ORDER-015-003',
    '00000000-0000-0000-0000-000000150103',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
    'tarpaulin_printing',
    'registered',
    'confirmed',
    'tarpaulin',
    1,
    NULL,
    NULL,
    150.00,
    'Estimate Regression Customer 015',
    'Tarpaulin Printing',
    '{"source":"estimate_test_015","sequence":3}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150204',
    'ESTIMATE-ORDER-015-004',
    '00000000-0000-0000-0000-000000150104',
    '00000000-0000-0000-0000-000000150002',
    '00000000-0000-0000-0000-000000150003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    30.00,
    'Estimate Regression Customer 015',
    'B&W Print',
    '{"source":"estimate_test_015","sequence":4}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150205',
    'ESTIMATE-ORDER-015-005',
    '00000000-0000-0000-0000-000000150105',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    40.00,
    'Estimate Regression Customer 015',
    'B&W Print',
    '{"source":"estimate_test_015","sequence":5}'::jsonb,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000150206',
    'ESTIMATE-ORDER-015-006',
    '00000000-0000-0000-0000-000000150106',
    '00000000-0000-0000-0000-000000150001',
    '00000000-0000-0000-0000-000000150003',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    50.00,
    'Estimate Regression Customer 015',
    'B&W Print',
    '{"source":"estimate_test_015","sequence":6}'::jsonb,
    now()
  )
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- VALID ESTIMATE RECORDS
-- ============================================================

INSERT INTO public.order_estimates (
  order_id,
  branch_id,
  queue_lane,
  calculation_mode,
  status,
  queue_wait_seconds,
  job_duration_seconds,
  earliest_ready_at,
  latest_ready_at,
  calculation_snapshot
)
VALUES
  (
    '00000000-0000-0000-0000-000000150201',
    '00000000-0000-0000-0000-000000150001',
    'standard',
    'queue_based',
    'available',
    120,
    60,
    now() + interval '2 minutes',
    now() + interval '3 minutes',
    '{"source":"standard_queue","position":1}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000150203',
    '00000000-0000-0000-0000-000000150001',
    'tarpaulin',
    'production_window',
    'available',
    0,
    172800,
    now() + interval '2 days',
    now() + interval '5 days',
    '{"source":"tarpaulin_window","day_basis":"calendar_days"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000150204',
    '00000000-0000-0000-0000-000000150002',
    'standard',
    'queue_based',
    'available',
    0,
    45,
    now() + interval '45 seconds',
    now() + interval '90 seconds',
    '{"source":"standard_queue","position":1}'::jsonb
  );

INSERT INTO public.order_estimates (
  order_id,
  branch_id,
  queue_lane,
  calculation_mode,
  status,
  unavailable_reason,
  calculation_snapshot
)
VALUES (
  '00000000-0000-0000-0000-000000150202',
  '00000000-0000-0000-0000-000000150001',
  'standard',
  'queue_based',
  'unavailable',
  'test_calculation_unavailable',
  '{"source":"structural_test","reason":"test_calculation_unavailable"}'::jsonb
);

INSERT INTO public.order_estimates (
  order_id,
  branch_id,
  queue_lane,
  calculation_mode,
  earliest_ready_at,
  latest_ready_at
)
VALUES (
  '00000000-0000-0000-0000-000000150205',
  '00000000-0000-0000-0000-000000150001',
  'standard',
  'queue_based',
  now() + interval '1 minute',
  now() + interval '2 minutes'
);

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.order_estimates
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000150201',
      '00000000-0000-0000-0000-000000150202',
      '00000000-0000-0000-0000-000000150203',
      '00000000-0000-0000-0000-000000150204',
      '00000000-0000-0000-0000-000000150205'
    )
  ),
  5::bigint,
  'all valid Standard, Tarpaulin, unavailable, and default fixtures are stored'
);

SELECT ok(
  (
    SELECT status = 'available'
      AND queue_wait_seconds = 0
      AND job_duration_seconds = 0
      AND calculation_snapshot = '{}'::jsonb
      AND calculated_at IS NOT NULL
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150205'
  ),
  'order-estimate defaults are database generated'
);

SELECT ok(
  (
    SELECT queue_lane = 'standard'
      AND calculation_mode = 'queue_based'
      AND queue_wait_seconds = 120
      AND job_duration_seconds = 60
      AND earliest_ready_at IS NOT NULL
      AND latest_ready_at >= earliest_ready_at
      AND unavailable_reason IS NULL
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150201'
  ),
  'available Standard estimate preserves queue-based ETC fields'
);

SELECT ok(
  (
    SELECT queue_lane = 'tarpaulin'
      AND calculation_mode = 'production_window'
      AND queue_wait_seconds = 0
      AND job_duration_seconds = 172800
      AND earliest_ready_at IS NOT NULL
      AND latest_ready_at >= earliest_ready_at
      AND unavailable_reason IS NULL
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150203'
  ),
  'available Tarpaulin estimate preserves a separate production window'
);

SELECT ok(
  (
    SELECT status = 'unavailable'
      AND earliest_ready_at IS NULL
      AND latest_ready_at IS NULL
      AND unavailable_reason =
        'test_calculation_unavailable'
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150202'
  ),
  'unavailable estimate preserves a neutral structural-test reason without ready timestamps'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_estimates
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000150201',
      '00000000-0000-0000-0000-000000150204',
      '00000000-0000-0000-0000-000000150205'
    )
      AND queue_lane = 'standard'
      AND calculation_mode = 'queue_based'
  ),
  3::bigint,
  'valid Standard fixtures use queue-based calculation mode'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_estimates
    WHERE order_id =
        '00000000-0000-0000-0000-000000150203'
      AND queue_lane = 'tarpaulin'
      AND calculation_mode = 'production_window'
  ),
  1::bigint,
  'valid Tarpaulin fixture uses production-window calculation mode'
);

-- ============================================================
-- NONNEGATIVE DURATION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      queue_wait_seconds,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      -1,
      now(),
      now()
    )
  $$,
  '23514',
  NULL::text,
  'queue_wait_seconds rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      job_duration_seconds,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      -1,
      now(),
      now()
    )
  $$,
  '23514',
  NULL::text,
  'job_duration_seconds rejects negative values'
);

-- ============================================================
-- READY-WINDOW AND STATUS-FIELD REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      now() + interval '2 hours',
      now() + interval '1 hour'
    )
  $$,
  '23514',
  NULL::text,
  'latest_ready_at cannot be earlier than earliest_ready_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'available',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'available estimate requires earliest_ready_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status,
      earliest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'available',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'available estimate requires latest_ready_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status,
      earliest_ready_at,
      latest_ready_at,
      unavailable_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'available',
      now(),
      now(),
      'should_be_null'
    )
  $$,
  '23514',
  NULL::text,
  'available estimate rejects unavailable_reason'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'unavailable'
    )
  $$,
  '23514',
  NULL::text,
  'unavailable estimate requires unavailable_reason'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status,
      earliest_ready_at,
      unavailable_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'unavailable',
      now(),
      'test_calculation_unavailable'
    )
  $$,
  '23514',
  NULL::text,
  'unavailable estimate rejects earliest_ready_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      status,
      latest_ready_at,
      unavailable_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      'unavailable',
      now(),
      'test_calculation_unavailable'
    )
  $$,
  '23514',
  NULL::text,
  'unavailable estimate rejects latest_ready_at'
);

-- ============================================================
-- PRIMARY-KEY AND FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150201',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      now(),
      now()
    )
  $$,
  '23505',
  NULL::text,
  'an order cannot have more than one current estimate'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      '00000000-0000-0000-0000-000000150001',
      'standard',
      'queue_based',
      now(),
      now()
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_estimates (
      order_id,
      branch_id,
      queue_lane,
      calculation_mode,
      earliest_ready_at,
      latest_ready_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000150206',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'standard',
      'queue_based',
      now(),
      now()
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch is rejected'
);

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000150201'
  $$,
  '23503',
  NULL::text,
  'an order referenced by an estimate cannot be deleted'
);

-- ============================================================
-- UPDATED_AT BEHAVIOR
--
-- Insert the fixture while user triggers are disabled, then
-- re-enable only the required timestamp trigger.
-- ============================================================

INSERT INTO public.order_estimates (
  order_id,
  branch_id,
  queue_lane,
  calculation_mode,
  earliest_ready_at,
  latest_ready_at,
  calculated_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000150206',
  '00000000-0000-0000-0000-000000150001',
  'standard',
  'queue_based',
  '2000-01-01 01:00:00+00',
  '2000-01-01 02:00:00+00',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

ALTER TABLE public.order_estimates
  ENABLE TRIGGER set_order_estimates_updated_at;

SELECT is(
  (
    SELECT updated_at
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150206'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.order_estimates
SET updated_at = '1999-01-01 00:00:00+00'
WHERE order_id =
  '00000000-0000-0000-0000-000000150206';

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150206'
  ),
  'updated_at trigger overrides a stale caller-supplied value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.order_estimates
    WHERE order_id =
      '00000000-0000-0000-0000-000000150206'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;