BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND ENUM EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.order_status_history') IS NOT NULL,
  'order_status_history table exists'
);

SELECT ok(
  to_regclass('public.orders') IS NOT NULL,
  'orders dependency exists'
);

SELECT ok(
  to_regclass('public.profiles') IS NOT NULL,
  'profiles dependency exists'
);

SELECT ok(
  to_regtype('public.order_status') IS NOT NULL,
  'order_status enum exists'
);

SELECT ok(
  to_regtype('public.status_change_actor') IS NOT NULL,
  'status_change_actor enum exists'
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
      AND type_record.typname = 'order_status'
  ),
  ARRAY[
    'pending',
    'confirmed',
    'processing',
    'ready_for_claiming',
    'completed'
  ]::text[],
  'order_status contains exactly the approved labels'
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
      AND type_record.typname = 'status_change_actor'
  ),
  ARRAY[
    'system',
    'customer',
    'admin',
    'payment_gateway'
  ]::text[],
  'status_change_actor contains exactly the approved labels'
);

-- ============================================================
-- EXACT 8-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_order_status_history_columns (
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

INSERT INTO expected_order_status_history_columns (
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
    'order_id',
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
    'from_status',
    'public',
    'order_status',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    4,
    'to_status',
    'public',
    'order_status',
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
    'actor_type',
    'public',
    'status_change_actor',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    6,
    'changed_by',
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
    'reason',
    'pg_catalog',
    'text',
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
    'changed_at',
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
      AND table_name = 'order_status_history'
  ),
  8::bigint,
  'order_status_history has exactly 8 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_status_history'
  ),
  ARRAY[
    'id',
    'order_id',
    'from_status',
    'to_status',
    'actor_type',
    'changed_by',
    'reason',
    'changed_at'
  ]::text[],
  'order_status_history has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_order_status_history_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'order_status_history'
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
  8::bigint,
  'all status-history columns match the approved type, nullability, default, identity, generation, and numeric contract'
);

SELECT ok(
  (
    SELECT is_identity = 'YES'
      AND identity_generation = 'ALWAYS'
      AND data_type = 'bigint'
      AND column_default IS NULL
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_status_history'
      AND column_name = 'id'
  ),
  'id is a bigint GENERATED ALWAYS identity column without an ordinary default'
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
      AND table_name = 'order_status_history'
      AND column_name = 'changed_at'
  ),
  'changed_at defaults to now()'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_status_history'
      AND column_name IN (
        'created_at',
        'updated_at'
      )
  ),
  'append-only status history has no created_at or updated_at column'
);

-- ============================================================
-- PRIMARY KEY AND FOREIGN KEYS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'order_status_history_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.order_status_history'::regclass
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
        'public.order_status_history'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'order_status_history has exactly one primary key'
);

CREATE TEMP VIEW order_status_history_fk_catalog AS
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
    'public.order_status_history'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_status_history_fk_catalog
    WHERE conname =
        'order_status_history_order_fkey'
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
    FROM order_status_history_fk_catalog
    WHERE conname =
        'order_status_history_changed_by_fkey'
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['changed_by']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'changed_by foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_status_history'::regclass
      AND contype = 'f'
  ),
  2::bigint,
  'order_status_history has exactly two foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_status_history'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'order_status_history has no separate UNIQUE table constraint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.order_status_history'::regclass
      AND contype = 'c'
  ),
  0::bigint,
  'order_status_history has no unapproved CHECK constraints'
);

-- ============================================================
-- REQUIRED INDEX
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
        'public.order_status_history'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'order_status_history_order_changed_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'order_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'changed_at'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND (
        index_record.indoption[1] & 1
      ) = 0
      AND index_record.indpred IS NULL
  ),
  'order history index is exact, ascending, valid, ready, live, and nonpartial'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Later migrations must add protected insertion, actor
-- validation, transition validation, and append-only triggers.
--
-- User-defined triggers are disabled only inside this rolled-
-- back transaction so this structural test remains durable.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- The test never updates or deletes a status-history row.
--
-- ROLLBACK removes inserted rows and restores transactional
-- trigger-state changes. Identity sequence values consumed by
-- the test may remain advanced, which is valid.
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

ALTER TABLE public.order_status_history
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
VALUES (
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
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE code = 'bw_print'
      AND allows_registered_orders = true
      AND allows_walk_in_orders = true
      AND requires_afa = true
      AND maximum_files = 10
      AND queue_lane = 'standard'
      AND estimate_mode = 'queue_based'
  ),
  1::bigint,
  'B&W Print prerequisite preserves the approved service contract'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000160001',
  'Status History Regression Branch 016',
  'Status History Regression Address 016',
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
VALUES
  (
    '00000000-0000-0000-0000-000000160002',
    'authenticated',
    'authenticated',
    'swiftpress-history-customer-016@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000160003',
    'authenticated',
    'authenticated',
    'swiftpress-history-admin-016@example.invalid',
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
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000160002',
    'Status History Customer 016',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000160003',
    'Status History Branch Admin 016',
    'branch_admin',
    '00000000-0000-0000-0000-000000160001',
    true
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000160002'
        AND full_name =
          'Status History Customer 016'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000160003'
        AND full_name =
          'Status History Branch Admin 016'
        AND role = 'branch_admin'
        AND branch_id =
          '00000000-0000-0000-0000-000000160001'
        AND is_active = true
      )
  ),
  2::bigint,
  'customer and Branch Admin profile prerequisites match the exact actor contract'
);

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
    '00000000-0000-0000-0000-000000160101',
    '00000000-0000-0000-0000-000000160001',
    '00000000-0000-0000-0000-000000160002',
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
    '{"source":"status_history_test_016","sequence":1}'::jsonb,
    '2026-01-01 00:00:00+00',
    '2026-01-01 00:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000160102',
    '00000000-0000-0000-0000-000000160001',
    '00000000-0000-0000-0000-000000160002',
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
    '{"source":"status_history_test_016","sequence":2}'::jsonb,
    '2026-01-02 00:00:00+00',
    '2026-01-02 00:00:00+00'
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
  confirmed_at,
  processing_started_at,
  ready_at,
  completed_at,
  created_at,
  updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000160201',
    'STATUS-HISTORY-ORDER-016-001',
    '00000000-0000-0000-0000-000000160101',
    '00000000-0000-0000-0000-000000160001',
    '00000000-0000-0000-0000-000000160002',
    'bw_print',
    'registered',
    'completed',
    'standard',
    1,
    'a4',
    1,
    10.00,
    'Status History Customer 016',
    'B&W Print',
    '{"source":"status_history_test_016","sequence":1}'::jsonb,
    '2026-01-01 01:00:00+00',
    '2026-01-01 02:00:00+00',
    '2026-01-01 03:00:00+00',
    '2026-01-01 04:00:00+00',
    '2026-01-01 00:00:00+00',
    '2026-01-01 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000160202',
    'STATUS-HISTORY-ORDER-016-002',
    '00000000-0000-0000-0000-000000160102',
    '00000000-0000-0000-0000-000000160001',
    '00000000-0000-0000-0000-000000160002',
    'bw_print',
    'registered',
    'confirmed',
    'standard',
    1,
    'a4',
    1,
    20.00,
    'Status History Customer 016',
    'B&W Print',
    '{"source":"status_history_test_016","sequence":2}'::jsonb,
    '2026-01-02 01:00:00+00',
    NULL,
    NULL,
    NULL,
    '2026-01-02 00:00:00+00',
    '2026-01-02 01:00:00+00'
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000160201'
        AND branch_id =
          '00000000-0000-0000-0000-000000160001'
        AND customer_id =
          '00000000-0000-0000-0000-000000160002'
        AND service_code = 'bw_print'
        AND order_type = 'registered'
        AND status = 'completed'
        AND queue_lane = 'standard'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000160202'
        AND branch_id =
          '00000000-0000-0000-0000-000000160001'
        AND customer_id =
          '00000000-0000-0000-0000-000000160002'
        AND service_code = 'bw_print'
        AND order_type = 'registered'
        AND status = 'confirmed'
        AND queue_lane = 'standard'
      )
  ),
  2::bigint,
  'referenced orders match the exact owner, branch, service, lane, type, and current-status fixture contract'
);

-- ============================================================
-- VALID APPEND-ONLY HISTORY RECORDS
-- ============================================================

INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  actor_type,
  changed_by,
  reason,
  changed_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000160201',
    NULL,
    'confirmed',
    'payment_gateway',
    NULL,
    'online_payment_verified',
    '2026-01-01 01:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000160201',
    'confirmed',
    'processing',
    'admin',
    '00000000-0000-0000-0000-000000160003',
    'production_started',
    '2026-01-01 02:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000160201',
    'processing',
    'ready_for_claiming',
    'admin',
    '00000000-0000-0000-0000-000000160003',
    'production_completed',
    '2026-01-01 03:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000160201',
    'ready_for_claiming',
    'completed',
    'admin',
    '00000000-0000-0000-0000-000000160003',
    'order_released',
    '2026-01-01 04:00:00+00'
  );

INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  actor_type,
  changed_by,
  reason
)
VALUES (
  '00000000-0000-0000-0000-000000160202',
  NULL,
  'confirmed',
  'payment_gateway',
  NULL,
  NULL
);

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000160201',
      '00000000-0000-0000-0000-000000160202'
    )
  ),
  5::bigint,
  'all valid initial and later status-history rows are stored'
);

SELECT ok(
  (
    SELECT min(id) > 0
      AND count(DISTINCT id) = count(*)
    FROM public.order_status_history
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000160201',
      '00000000-0000-0000-0000-000000160202'
    )
  ),
  'identity values are generated, positive, and distinct'
);

SELECT is(
  (
    SELECT array_agg(
      to_status::text
      ORDER BY changed_at
    )
    FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000160201'
  ),
  ARRAY[
    'confirmed',
    'processing',
    'ready_for_claiming',
    'completed'
  ]::text[],
  'completed-order history preserves the approved forward sequence'
);

SELECT ok(
  (
    SELECT from_status IS NULL
    FROM public.order_status_history
    WHERE order_id =
        '00000000-0000-0000-0000-000000160201'
      AND to_status = 'confirmed'
  ),
  'initial history row permits null from_status'
);

WITH ordered_history AS (
  SELECT
    row_number() OVER (
      ORDER BY changed_at
    ) AS sequence_number,
    from_status::text AS from_status,
    lag(to_status::text) OVER (
      ORDER BY changed_at
    ) AS previous_to_status
  FROM public.order_status_history
  WHERE order_id =
    '00000000-0000-0000-0000-000000160201'
)
SELECT ok(
  (
    SELECT bool_and(
      from_status = previous_to_status
    )
    FROM ordered_history
    WHERE sequence_number > 1
  ),
  'valid fixture transitions form a continuous status chain'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM public.order_status_history
    WHERE actor_type = 'payment_gateway'
      AND changed_by IS NOT NULL
      AND order_id IN (
        '00000000-0000-0000-0000-000000160201',
        '00000000-0000-0000-0000-000000160202'
      )
  ),
  'payment-gateway fixture rows use null changed_by attribution'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id =
        '00000000-0000-0000-0000-000000160201'
      AND actor_type = 'admin'
      AND changed_by =
        '00000000-0000-0000-0000-000000160003'
  ),
  3::bigint,
  'administrator fixture rows preserve the acting profile'
);

SELECT ok(
  (
    SELECT reason = 'production_completed'
    FROM public.order_status_history
    WHERE order_id =
        '00000000-0000-0000-0000-000000160201'
      AND to_status = 'ready_for_claiming'
  )
  AND
  (
    SELECT reason IS NULL
    FROM public.order_status_history
    WHERE order_id =
        '00000000-0000-0000-0000-000000160202'
      AND to_status = 'confirmed'
  ),
  'reason preserves trusted text while remaining optional'
);

SELECT ok(
  (
    SELECT changed_at IS NOT NULL
    FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000160202'
  ),
  'changed_at default is database generated'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000160201'
  ),
  4::bigint,
  'one order may have multiple append-only history rows'
);

-- ============================================================
-- NULLABILITY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      actor_type
    )
    VALUES (
      NULL,
      NULL,
      'confirmed',
      'system'
    )
  $$,
  '23502',
  NULL::text,
  'order_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      actor_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000160202',
      'confirmed',
      NULL,
      'admin'
    )
  $$,
  '23502',
  NULL::text,
  'to_status rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      actor_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000160202',
      'confirmed',
      'processing',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'actor_type rejects null'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      actor_type
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      NULL,
      'confirmed',
      'system'
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      actor_type,
      changed_by
    )
    VALUES (
      '00000000-0000-0000-0000-000000160202',
      'confirmed',
      'processing',
      'admin',
      'ffffffff-ffff-ffff-ffff-ffffffffffff'
    )
  $$,
  '23503',
  NULL::text,
  'unknown changed_by profile is rejected'
);

-- ============================================================
-- GENERATED-ALWAYS IDENTITY REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_status_history (
      id,
      order_id,
      from_status,
      to_status,
      actor_type
    )
    VALUES (
      999999,
      '00000000-0000-0000-0000-000000160202',
      'confirmed',
      'processing',
      'system'
    )
  $$,
  '428C9',
  NULL::text,
  'normal application insert cannot supply a non-default identity value'
);

-- ============================================================
-- PARENT DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000160201'
  $$,
  '23503',
  NULL::text,
  'order referenced by status history cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000160003'
  $$,
  '23503',
  NULL::text,
  'profile referenced as changed_by cannot be deleted'
);

SELECT * FROM finish();

ROLLBACK;