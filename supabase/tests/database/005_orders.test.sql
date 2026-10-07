BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.orders') IS NOT NULL,
  'orders table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COMPLETE 24-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_orders_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_orders_columns (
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
  (1,  'id',                             'pg_catalog', 'uuid',         'NO',  true,  NULL, NULL),
  (2,  'order_reference',                'pg_catalog', 'text',         'NO',  false, NULL, NULL),
  (3,  'submission_id',                  'pg_catalog', 'uuid',         'NO',  false, NULL, NULL),
  (4,  'branch_id',                      'pg_catalog', 'uuid',         'NO',  false, NULL, NULL),
  (5,  'customer_id',                    'pg_catalog', 'uuid',         'YES', false, NULL, NULL),
  (6,  'guest_session_id',               'pg_catalog', 'uuid',         'YES', false, NULL, NULL),
  (7,  'service_code',                   'pg_catalog', 'text',         'NO',  false, NULL, NULL),
  (8,  'order_type',                     'public',     'order_type',   'NO',  false, NULL, NULL),
  (9,  'status',                         'public',     'order_status', 'NO',  false, NULL, NULL),
  (10, 'queue_lane',                     'public',     'queue_lane',   'NO',  false, NULL, NULL),
  (11, 'quantity',                       'pg_catalog', 'int4',         'NO',  true,  NULL, NULL),
  (12, 'paper_size',                     'public',     'paper_size',   'YES', false, NULL, NULL),
  (13, 'total_pages',                    'pg_catalog', 'int4',         'YES', false, NULL, NULL),
  (14, 'total_amount',                   'pg_catalog', 'numeric',      'NO',  false, 12,   2),
  (15, 'uses_provisional_configuration', 'pg_catalog', 'bool',         'NO',  true,  NULL, NULL),
  (16, 'customer_display_name_snapshot', 'pg_catalog', 'text',         'NO',  true,  NULL, NULL),
  (17, 'service_display_name_snapshot',  'pg_catalog', 'text',         'NO',  false, NULL, NULL),
  (18, 'pricing_snapshot',               'pg_catalog', 'jsonb',        'NO',  true,  NULL, NULL),
  (19, 'created_at',                     'pg_catalog', 'timestamptz',  'NO',  true,  NULL, NULL),
  (20, 'confirmed_at',                   'pg_catalog', 'timestamptz',  'YES', false, NULL, NULL),
  (21, 'processing_started_at',          'pg_catalog', 'timestamptz',  'YES', false, NULL, NULL),
  (22, 'ready_at',                       'pg_catalog', 'timestamptz',  'YES', false, NULL, NULL),
  (23, 'completed_at',                   'pg_catalog', 'timestamptz',  'YES', false, NULL, NULL),
  (24, 'updated_at',                     'pg_catalog', 'timestamptz',  'NO',  true,  NULL, NULL);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'orders'
  ),
  24::bigint,
  'orders has exactly 24 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'orders'
  ),
  ARRAY[
    'id',
    'order_reference',
    'submission_id',
    'branch_id',
    'customer_id',
    'guest_session_id',
    'service_code',
    'order_type',
    'status',
    'queue_lane',
    'quantity',
    'paper_size',
    'total_pages',
    'total_amount',
    'uses_provisional_configuration',
    'customer_display_name_snapshot',
    'service_display_name_snapshot',
    'pricing_snapshot',
    'created_at',
    'confirmed_at',
    'processing_started_at',
    'ready_at',
    'completed_at',
    'updated_at'
  ]::text[],
  'orders has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_orders_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'orders'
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
      AND (
        expected.numeric_precision IS NULL
        OR actual.numeric_precision =
          expected.numeric_precision
      )
      AND (
        expected.numeric_scale IS NULL
        OR actual.numeric_scale =
          expected.numeric_scale
      )
  ),
  24::bigint,
  'all columns match schema, type, nullability, default presence, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_orders_columns AS expected
    LEFT JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'orders'
      AND actual.ordinal_position =
        expected.ordinal_position
      AND actual.column_name =
        expected.column_name
    WHERE actual.column_name IS NULL
  ),
  0::bigint,
  'no expected Orders column is missing'
);

SELECT ok(
  (
    SELECT position(
      'gen_random_uuid()'
      IN lower(
        replace(
          replace(column_default, 'public.', ''),
          'extensions.',
          ''
        )
      )
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'orders'
      AND column_name = 'id'
  ),
  'id default calls gen_random_uuid()'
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
      AND table_name = 'orders'
      AND column_name = 'created_at'
  ),
  'created_at default calls now()'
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
      AND table_name = 'orders'
      AND column_name = 'updated_at'
  ),
  'updated_at default calls now()'
);

-- ============================================================
-- EXACT PRIMARY-KEY AND UNIQUE CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'orders_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.orders'::regclass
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
  'orders_pkey is the exact primary key on orders.id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'orders_order_reference_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.orders'::regclass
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
      ) = ARRAY['order_reference']::text[]
  ),
  'order_reference has the exact named unique constraint'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'orders_submission_id_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.orders'::regclass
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
  'submission_id has the exact named unique constraint'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW order_test_fk_catalog AS
SELECT
  constraint_record.conname,
  constraint_record.contype,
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
    'public.orders'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_test_fk_catalog
    WHERE conname = 'orders_submission_fkey'
      AND contype = 'f'
      AND conrelid = 'public.orders'::regclass
      AND confrelid =
        'public.order_submissions'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['submission_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'orders_submission_fkey has the exact child, parent, and RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_test_fk_catalog
    WHERE conname = 'orders_branch_fkey'
      AND contype = 'f'
      AND conrelid = 'public.orders'::regclass
      AND confrelid = 'public.branches'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['branch_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'orders_branch_fkey has the exact child, parent, and RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_test_fk_catalog
    WHERE conname = 'orders_customer_fkey'
      AND contype = 'f'
      AND conrelid = 'public.orders'::regclass
      AND confrelid = 'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['customer_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'orders_customer_fkey has the exact child, parent, and RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_test_fk_catalog
    WHERE conname = 'orders_guest_session_fkey'
      AND contype = 'f'
      AND conrelid = 'public.orders'::regclass
      AND confrelid =
        'public.guest_sessions'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['guest_session_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'orders_guest_session_fkey has the exact child, parent, and RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_test_fk_catalog
    WHERE conname = 'orders_service_fkey'
      AND contype = 'f'
      AND conrelid = 'public.orders'::regclass
      AND confrelid = 'public.services'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['service_code']::text[]
      AND parent_columns =
        ARRAY['code']::text[]
  ),
  'orders_service_fkey has the exact child, parent, and RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM order_test_fk_catalog
  ),
  5::bigint,
  'orders has exactly five foreign keys'
);

-- ============================================================
-- CHECK-CONSTRAINT EXISTENCE
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_reference_not_blank_check'
      AND contype = 'c'
  ),
  'reference nonblank constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'orders_ownership_check'
      AND contype = 'c'
  ),
  'ownership constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_registered_pending_check'
      AND contype = 'c'
  ),
  'registered Pending prohibition exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_walk_in_service_check'
      AND contype = 'c'
  ),
  'walk-in service constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_service_queue_lane_check'
      AND contype = 'c'
  ),
  'service and queue-lane constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'orders_quantity_check'
      AND contype = 'c'
  ),
  'quantity constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'orders_total_pages_check'
      AND contype = 'c'
  ),
  'total-pages constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'orders_total_amount_check'
      AND contype = 'c'
  ),
  'total-amount constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_customer_display_name_not_blank_check'
      AND contype = 'c'
  ),
  'customer display-name constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_service_display_name_not_blank_check'
      AND contype = 'c'
  ),
  'service display-name constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_pricing_snapshot_object_check'
      AND contype = 'c'
  ),
  'pricing snapshot object constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_status_timestamp_matrix_check'
      AND contype = 'c'
  ),
  'status and timestamp matrix constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_confirmed_at_chronology_check'
      AND contype = 'c'
  ),
  'confirmed chronology constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_processing_started_at_chronology_check'
      AND contype = 'c'
  ),
  'processing chronology constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_ready_at_chronology_check'
      AND contype = 'c'
  ),
  'ready chronology constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname =
        'orders_completed_at_chronology_check'
      AND contype = 'c'
  ),
  'completed chronology constraint exists'
);

-- ============================================================
-- INDEX CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_class.relname =
        'one_order_per_guest_session_uidx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.orders'::regclass
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'guest_session_id'
      AND index_record.indpred IS NOT NULL
      AND position(
        'guest_session_id IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'guest-session index has the exact partial unique contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_class.relname =
        'orders_branch_status_created_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.orders'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 3
      AND pg_get_indexdef(
        index_record.indexrelid, 1, true
      ) = 'branch_id'
      AND pg_get_indexdef(
        index_record.indexrelid, 2, true
      ) = 'status'
      AND pg_get_indexdef(
        index_record.indexrelid, 3, true
      ) = 'created_at'
      AND pg_index_column_has_property(
        index_record.indexrelid,
        3,
        'desc'
      ) IS TRUE
  ),
  'branch/status/created index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_class.relname =
        'orders_customer_created_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.orders'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid, 1, true
      ) = 'customer_id'
      AND pg_get_indexdef(
        index_record.indexrelid, 2, true
      ) = 'created_at'
      AND pg_index_column_has_property(
        index_record.indexrelid,
        2,
        'desc'
      ) IS TRUE
  ),
  'customer/created index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_class.relname =
        'orders_service_created_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.orders'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid, 1, true
      ) = 'service_code'
      AND pg_get_indexdef(
        index_record.indexrelid, 2, true
      ) = 'created_at'
      AND pg_index_column_has_property(
        index_record.indexrelid,
        2,
        'desc'
      ) IS TRUE
  ),
  'service/created index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_class.relname = 'orders_completed_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.orders'::regclass
      AND index_record.indisunique = false
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid, 1, true
      ) = 'completed_at'
      AND index_record.indpred IS NOT NULL
      AND position(
        'completed_at IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'completed-order partial index is exact'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER CONTRACT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
        'set_orders_updated_at'
      AND trigger_record.tgrelid =
        'public.orders'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgtype = 19
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
  ),
  'updated_at trigger is exactly BEFORE UPDATE FOR EACH ROW using public.set_updated_at()'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid = 'public.orders'::regclass
      AND tgname = 'set_orders_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one noninternal Orders updated_at trigger exists'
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
  'tarpaulin_printing',
  'Tarpaulin Printing',
  true,
  false,
  false,
  1,
  ARRAY['pdf', 'docx', 'png', 'jpg', 'jpeg'],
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
    WHERE
      (
        code = 'bw_print'
        AND display_name = 'B&W Print'
        AND is_active = true
        AND allows_registered_orders = true
        AND allows_walk_in_orders = true
        AND requires_afa = true
        AND maximum_files = 10
        AND queue_lane = 'standard'
        AND estimate_mode = 'queue_based'
      )
      OR
      (
        code = 'tarpaulin_printing'
        AND display_name = 'Tarpaulin Printing'
        AND is_active = true
        AND allows_registered_orders = true
        AND allows_walk_in_orders = false
        AND requires_afa = false
        AND maximum_files = 1
        AND queue_lane = 'tarpaulin'
        AND estimate_mode = 'production_window'
      )
  ),
  2::bigint,
  'fixed service prerequisites match their contracts'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000050001',
  'Orders Regression Branch 005',
  'Orders Regression Address 005',
  true
)
ON CONFLICT DO NOTHING;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000050001';

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000050001'
      AND name = 'Orders Regression Branch 005'
      AND address = 'Orders Regression Address 005'
      AND is_active = true
  ),
  1::bigint,
  'test branch matches its contract'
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
  '00000000-0000-0000-0000-000000050002',
  'authenticated',
  'authenticated',
  'swiftpress-orders-test-005@example.invalid',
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
  '00000000-0000-0000-0000-000000050002',
  'Orders Regression Customer 005',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000050002'
      AND full_name =
        'Orders Regression Customer 005'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'test customer matches its contract'
);

-- ============================================================
-- TEMPORARY GUEST AND SUBMISSION FIXTURES
-- ============================================================

CREATE TEMP TABLE order_test_guests (
  seq integer PRIMARY KEY,
  id uuid NOT NULL UNIQUE,
  token_hash text NOT NULL UNIQUE
) ON COMMIT DROP;

INSERT INTO order_test_guests (
  seq,
  id,
  token_hash
)
SELECT
  sequence_number,
  gen_random_uuid(),
  'order_test_guest_005_' ||
    sequence_number::text ||
    '_' ||
    gen_random_uuid()::text
FROM generate_series(1, 60) AS sequence_number;

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash
)
SELECT
  id,
  '00000000-0000-0000-0000-000000050001',
  token_hash
FROM order_test_guests
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.guest_sessions AS session_record
    JOIN order_test_guests AS fixture
      ON fixture.id = session_record.id
    WHERE session_record.branch_id =
      '00000000-0000-0000-0000-000000050001'
      AND session_record.status = 'open'
  ),
  60::bigint,
  'all temporary guest prerequisites are available'
);

CREATE TEMP TABLE order_test_submissions (
  seq integer PRIMARY KEY,
  id uuid NOT NULL UNIQUE,
  order_type public.order_type NOT NULL,
  service_code text NOT NULL,
  guest_seq integer
) ON COMMIT DROP;

INSERT INTO order_test_submissions (
  seq,
  id,
  order_type,
  service_code,
  guest_seq
)
SELECT
  sequence_number,
  gen_random_uuid(),
  CASE
    WHEN sequence_number <= 60
      THEN 'registered'::public.order_type
    ELSE 'walk_in'::public.order_type
  END,
  CASE
    WHEN sequence_number = 3
      THEN 'tarpaulin_printing'
    ELSE 'bw_print'
  END,
  CASE
    WHEN sequence_number <= 60
      THEN NULL
    ELSE sequence_number - 60
  END
FROM generate_series(1, 120) AS sequence_number;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  quantity,
  total_pages,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount,
  calculation_snapshot
)
SELECT
  submission_fixture.id,
  '00000000-0000-0000-0000-000000050001',
  CASE
    WHEN submission_fixture.order_type = 'registered'
      THEN '00000000-0000-0000-0000-000000050002'::uuid
    ELSE NULL
  END,
  CASE
    WHEN submission_fixture.guest_seq IS NULL
      THEN NULL
    ELSE (
      SELECT guest_fixture.id
      FROM order_test_guests AS guest_fixture
      WHERE guest_fixture.seq =
        submission_fixture.guest_seq
    )
  END,
  submission_fixture.service_code,
  submission_fixture.order_type,
  1,
  CASE
    WHEN submission_fixture.service_code =
      'tarpaulin_printing'
      THEN NULL
    ELSE 1
  END,
  10.00,
  0.00,
  0.00,
  10.00,
  '{"source":"test_005"}'::jsonb
FROM order_test_submissions AS submission_fixture
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions AS submission_record
    JOIN order_test_submissions AS fixture
      ON fixture.id = submission_record.id
    WHERE submission_record.branch_id =
      '00000000-0000-0000-0000-000000050001'
  ),
  120::bigint,
  'all temporary submission prerequisites are available'
);

-- ============================================================
-- TEST-ONLY INSERT HELPER
-- ============================================================

CREATE OR REPLACE FUNCTION pg_temp.insert_test_order(
  p_submission_seq integer,
  p_reference text,
  p_order_type public.order_type
    DEFAULT 'registered'::public.order_type,
  p_status public.order_status
    DEFAULT 'confirmed'::public.order_status,
  p_service_code text DEFAULT 'bw_print',
  p_queue_lane public.queue_lane
    DEFAULT 'standard'::public.queue_lane,
  p_customer_id uuid
    DEFAULT '00000000-0000-0000-0000-000000050002'::uuid,
  p_guest_seq integer DEFAULT NULL,
  p_quantity integer DEFAULT 1,
  p_total_pages integer DEFAULT 1,
  p_total_amount numeric DEFAULT 10.00,
  p_customer_name text
    DEFAULT 'Orders Regression Customer 005',
  p_service_name text DEFAULT 'B&W Print',
  p_pricing_snapshot jsonb
    DEFAULT '{"source":"test_005","total":10.00}'::jsonb,
  p_created_at timestamptz
    DEFAULT '2026-01-01 00:00:00+00',
  p_confirmed_at timestamptz
    DEFAULT '2026-01-01 00:01:00+00',
  p_processing_started_at timestamptz DEFAULT NULL,
  p_ready_at timestamptz DEFAULT NULL,
  p_completed_at timestamptz DEFAULT NULL
)
RETURNS void
LANGUAGE sql
SET search_path = pg_temp, public, pg_catalog
AS $function$
  INSERT INTO public.orders (
    order_reference,
    submission_id,
    branch_id,
    customer_id,
    guest_session_id,
    service_code,
    order_type,
    status,
    queue_lane,
    quantity,
    paper_size,
    total_pages,
    total_amount,
    uses_provisional_configuration,
    customer_display_name_snapshot,
    service_display_name_snapshot,
    pricing_snapshot,
    created_at,
    confirmed_at,
    processing_started_at,
    ready_at,
    completed_at
  )
  VALUES (
    p_reference,
    (
      SELECT fixture.id
      FROM pg_temp.order_test_submissions AS fixture
      WHERE fixture.seq = p_submission_seq
    ),
    '00000000-0000-0000-0000-000000050001',
    p_customer_id,
    CASE
      WHEN p_guest_seq IS NULL THEN NULL
      ELSE (
        SELECT fixture.id
        FROM pg_temp.order_test_guests AS fixture
        WHERE fixture.seq = p_guest_seq
      )
    END,
    p_service_code,
    p_order_type,
    p_status,
    p_queue_lane,
    p_quantity,
    NULL,
    p_total_pages,
    p_total_amount,
    false,
    p_customer_name,
    p_service_name,
    p_pricing_snapshot,
    p_created_at,
    p_confirmed_at,
    p_processing_started_at,
    p_ready_at,
    p_completed_at
  );
$function$;

-- ============================================================
-- SEMANTIC DEFAULTS
-- ============================================================

INSERT INTO public.orders (
  order_reference,
  submission_id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  queue_lane,
  total_pages,
  total_amount,
  service_display_name_snapshot,
  confirmed_at
)
VALUES (
  'ORD-005-DEFAULTS',
  (
    SELECT id
    FROM order_test_submissions
    WHERE seq = 40
  ),
  '00000000-0000-0000-0000-000000050001',
  '00000000-0000-0000-0000-000000050002',
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  1,
  10.00,
  'B&W Print',
  now()
);

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  'id default generates a UUID'
);

SELECT is(
  (
    SELECT quantity
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  1,
  'quantity defaults to 1'
);

SELECT is(
  (
    SELECT uses_provisional_configuration
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  false,
  'provisional-configuration flag defaults to false'
);

SELECT is(
  (
    SELECT customer_display_name_snapshot
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  'Walk-in Customer',
  'customer snapshot defaults to Walk-in Customer'
);

SELECT is(
  (
    SELECT pricing_snapshot
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  '{}'::jsonb,
  'pricing snapshot defaults to an empty object structurally'
);

SELECT ok(
  (
    SELECT created_at = now()
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT updated_at = now()
    FROM public.orders
    WHERE order_reference = 'ORD-005-DEFAULTS'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- VALID STATUS STATES
-- ============================================================

SELECT pg_temp.insert_test_order(
  1,
  'ORD-005-REG-STANDARD-CONFIRMED'
);

SELECT pg_temp.insert_test_order(
  3,
  'ORD-005-REG-TARPAULIN-CONFIRMED',
  p_service_code => 'tarpaulin_printing',
  p_queue_lane => 'tarpaulin',
  p_total_pages => NULL,
  p_service_name => 'Tarpaulin Printing'
);

SELECT pg_temp.insert_test_order(
  61,
  'ORD-005-WALKIN-PENDING',
  p_order_type => 'walk_in',
  p_status => 'pending',
  p_customer_id => NULL,
  p_guest_seq => 1,
  p_customer_name => 'Walk-in Customer 005',
  p_confirmed_at => NULL
);

SELECT pg_temp.insert_test_order(
  62,
  'ORD-005-WALKIN-CONFIRMED',
  p_order_type => 'walk_in',
  p_status => 'confirmed',
  p_customer_id => NULL,
  p_guest_seq => 2,
  p_customer_name => 'Walk-in Customer 005'
);

SELECT pg_temp.insert_test_order(
  63,
  'ORD-005-WALKIN-PROCESSING',
  p_order_type => 'walk_in',
  p_status => 'processing',
  p_customer_id => NULL,
  p_guest_seq => 3,
  p_customer_name => 'Walk-in Customer 005',
  p_processing_started_at =>
    '2026-01-01 00:02:00+00'
);

SELECT pg_temp.insert_test_order(
  64,
  'ORD-005-WALKIN-READY',
  p_order_type => 'walk_in',
  p_status => 'ready_for_claiming',
  p_customer_id => NULL,
  p_guest_seq => 4,
  p_customer_name => 'Walk-in Customer 005',
  p_processing_started_at =>
    '2026-01-01 00:02:00+00',
  p_ready_at =>
    '2026-01-01 00:03:00+00'
);

SELECT pg_temp.insert_test_order(
  65,
  'ORD-005-WALKIN-COMPLETED',
  p_order_type => 'walk_in',
  p_status => 'completed',
  p_customer_id => NULL,
  p_guest_seq => 5,
  p_customer_name => 'Walk-in Customer 005',
  p_processing_started_at =>
    '2026-01-01 00:02:00+00',
  p_ready_at =>
    '2026-01-01 00:03:00+00',
  p_completed_at =>
    '2026-01-01 00:04:00+00'
);

SELECT is((
  SELECT count(*)
  FROM public.orders
  WHERE order_reference = 'ORD-005-WALKIN-PENDING'
    AND status = 'pending'
    AND confirmed_at IS NULL
    AND processing_started_at IS NULL
    AND ready_at IS NULL
    AND completed_at IS NULL
), 1::bigint, 'valid Pending state is accepted');

SELECT is((
  SELECT count(*)
  FROM public.orders
  WHERE order_reference =
    'ORD-005-REG-STANDARD-CONFIRMED'
    AND status = 'confirmed'
    AND confirmed_at IS NOT NULL
    AND processing_started_at IS NULL
    AND ready_at IS NULL
    AND completed_at IS NULL
), 1::bigint, 'valid Confirmed state is accepted');

SELECT is((
  SELECT count(*)
  FROM public.orders
  WHERE order_reference =
    'ORD-005-WALKIN-PROCESSING'
    AND status = 'processing'
    AND confirmed_at IS NOT NULL
    AND processing_started_at IS NOT NULL
    AND ready_at IS NULL
    AND completed_at IS NULL
), 1::bigint, 'valid Processing state is accepted');

SELECT is((
  SELECT count(*)
  FROM public.orders
  WHERE order_reference = 'ORD-005-WALKIN-READY'
    AND status = 'ready_for_claiming'
    AND confirmed_at IS NOT NULL
    AND processing_started_at IS NOT NULL
    AND ready_at IS NOT NULL
    AND completed_at IS NULL
), 1::bigint, 'valid Ready state is accepted');

SELECT is((
  SELECT count(*)
  FROM public.orders
  WHERE order_reference =
    'ORD-005-WALKIN-COMPLETED'
    AND status = 'completed'
    AND confirmed_at IS NOT NULL
    AND processing_started_at IS NOT NULL
    AND ready_at IS NOT NULL
    AND completed_at IS NOT NULL
), 1::bigint, 'valid Completed state is accepted');

-- ============================================================
-- UNIQUENESS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      2,
      'ORD-005-REG-STANDARD-CONFIRMED'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate order references are rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      1,
      'ORD-005-DUPLICATE-SUBMISSION'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate submission conversion is rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      66,
      'ORD-005-DUPLICATE-GUEST',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => 1,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL
    )
  $$,
  '23505',
  NULL::text,
  'duplicate non-null guest conversion is rejected'
);

SELECT ok(
  (
    SELECT count(*)
    FROM public.orders
    WHERE guest_session_id IS NULL
  ) >= 3,
  'multiple registered orders may have null guest_session_id'
);

-- ============================================================
-- OWNERSHIP AND QUEUE-LANE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(4, '   ')
  $$,
  '23514',
  NULL::text,
  'blank order references are rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      5,
      'ORD-005-REGISTERED-PENDING',
      p_status => 'pending',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'registered Pending orders are rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      6,
      'ORD-005-REG-MISSING-CUSTOMER',
      p_customer_id => NULL
    )
  $$,
  '23514',
  NULL::text,
  'registered orders require customer_id'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      7,
      'ORD-005-REG-WITH-GUEST',
      p_guest_seq => 6
    )
  $$,
  '23514',
  NULL::text,
  'registered orders reject guest_session_id'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      8,
      'ORD-005-REG-BOTH-OWNERS',
      p_guest_seq => 7
    )
  $$,
  '23514',
  NULL::text,
  'registered orders reject both owners'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      9,
      'ORD-005-REG-NEITHER-OWNER',
      p_customer_id => NULL,
      p_guest_seq => NULL
    )
  $$,
  '23514',
  NULL::text,
  'registered orders reject neither owner'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      67,
      'ORD-005-WALKIN-MISSING-GUEST',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => NULL,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'walk-in orders require guest_session_id'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      68,
      'ORD-005-WALKIN-WITH-CUSTOMER',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_guest_seq => NULL,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'walk-in orders reject customer_id'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      69,
      'ORD-005-WALKIN-BOTH-OWNERS',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_guest_seq => 8,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'walk-in orders reject both owners'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      70,
      'ORD-005-WALKIN-NEITHER-OWNER',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => NULL,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'walk-in orders reject neither owner'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      71,
      'ORD-005-WALKIN-TARPAULIN',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_service_code => 'tarpaulin_printing',
      p_queue_lane => 'tarpaulin',
      p_customer_id => NULL,
      p_guest_seq => 11,
      p_total_pages => NULL,
      p_customer_name => 'Walk-in Customer 005',
      p_service_name => 'Tarpaulin Printing',
      p_confirmed_at => NULL
    )
  $$,
  '23514',
  NULL::text,
  'walk-in Tarpaulin orders are rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      10,
      'ORD-005-TARPAULIN-STANDARD-LANE',
      p_service_code => 'tarpaulin_printing',
      p_queue_lane => 'standard',
      p_total_pages => NULL,
      p_service_name => 'Tarpaulin Printing'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin service rejects Standard lane'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      11,
      'ORD-005-STANDARD-TARPAULIN-LANE',
      p_queue_lane => 'tarpaulin'
    )
  $$,
  '23514',
  NULL::text,
  'non-Tarpaulin service rejects Tarpaulin lane'
);

-- ============================================================
-- VALUE AND SNAPSHOT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(12, 'ORD-005-QUANTITY-ZERO', p_quantity => 0) $$,
  '23514',
  NULL::text,
  'quantity rejects zero'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(13, 'ORD-005-QUANTITY-NEGATIVE', p_quantity => -1) $$,
  '23514',
  NULL::text,
  'quantity rejects negative values'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(14, 'ORD-005-PAGES-ZERO', p_total_pages => 0) $$,
  '23514',
  NULL::text,
  'total_pages rejects zero'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(15, 'ORD-005-PAGES-NEGATIVE', p_total_pages => -1) $$,
  '23514',
  NULL::text,
  'total_pages rejects negative values'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(16, 'ORD-005-TOTAL-ZERO', p_total_amount => 0.00) $$,
  '23514',
  NULL::text,
  'total_amount rejects zero'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(17, 'ORD-005-TOTAL-NEGATIVE', p_total_amount => -1.00) $$,
  '23514',
  NULL::text,
  'total_amount rejects negative values'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(18, 'ORD-005-BLANK-CUSTOMER', p_customer_name => '   ') $$,
  '23514',
  NULL::text,
  'blank customer snapshot is rejected'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(19, 'ORD-005-BLANK-SERVICE', p_service_name => '   ') $$,
  '23514',
  NULL::text,
  'blank service snapshot is rejected'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(20, 'ORD-005-PRICING-ARRAY', p_pricing_snapshot => '[1]'::jsonb) $$,
  '23514',
  NULL::text,
  'pricing snapshot rejects arrays'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(21, 'ORD-005-PRICING-STRING', p_pricing_snapshot => '"x"'::jsonb) $$,
  '23514',
  NULL::text,
  'pricing snapshot rejects strings'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(22, 'ORD-005-PRICING-NULL', p_pricing_snapshot => NULL) $$,
  '23502',
  NULL::text,
  'pricing snapshot rejects SQL null'
);

-- ============================================================
-- STATUS-MATRIX REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      23,
      'ORD-005-PENDING-WITH-CONFIRMED',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => 12,
      p_customer_name => 'Walk-in Customer 005'
    )
  $$,
  '23514',
  NULL::text,
  'Pending rejects confirmed_at'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      24,
      'ORD-005-PENDING-WITH-PROCESSING',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => 13,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL,
      p_processing_started_at =>
        '2026-01-01 00:02:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Pending rejects processing_started_at'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      25,
      'ORD-005-PENDING-WITH-READY',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => 14,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL,
      p_ready_at => '2026-01-01 00:03:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Pending rejects ready_at'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order(
      26,
      'ORD-005-PENDING-WITH-COMPLETED',
      p_order_type => 'walk_in',
      p_status => 'pending',
      p_customer_id => NULL,
      p_guest_seq => 15,
      p_customer_name => 'Walk-in Customer 005',
      p_confirmed_at => NULL,
      p_completed_at => '2026-01-01 00:04:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Pending rejects completed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(27, 'ORD-005-CONFIRMED-NO-CONFIRMED', p_status => 'confirmed', p_confirmed_at => NULL) $$,
  '23514',
  NULL::text,
  'Confirmed requires confirmed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(28, 'ORD-005-CONFIRMED-WITH-PROCESSING', p_status => 'confirmed', p_processing_started_at => '2026-01-01 00:02:00+00') $$,
  '23514',
  NULL::text,
  'Confirmed rejects processing_started_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(41, 'ORD-005-CONFIRMED-WITH-READY', p_status => 'confirmed', p_ready_at => '2026-01-01 00:03:00+00') $$,
  '23514',
  NULL::text,
  'Confirmed rejects ready_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(42, 'ORD-005-CONFIRMED-WITH-COMPLETED', p_status => 'confirmed', p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Confirmed rejects completed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(29, 'ORD-005-PROCESSING-NO-CONFIRMED', p_status => 'processing', p_confirmed_at => NULL, p_processing_started_at => '2026-01-01 00:02:00+00') $$,
  '23514',
  NULL::text,
  'Processing requires confirmed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(30, 'ORD-005-PROCESSING-NO-START', p_status => 'processing', p_processing_started_at => NULL) $$,
  '23514',
  NULL::text,
  'Processing requires processing_started_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(43, 'ORD-005-PROCESSING-WITH-READY', p_status => 'processing', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:03:00+00') $$,
  '23514',
  NULL::text,
  'Processing rejects ready_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(44, 'ORD-005-PROCESSING-WITH-COMPLETED', p_status => 'processing', p_processing_started_at => '2026-01-01 00:02:00+00', p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Processing rejects completed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(31, 'ORD-005-READY-NO-CONFIRMED', p_status => 'ready_for_claiming', p_confirmed_at => NULL, p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:03:00+00') $$,
  '23514',
  NULL::text,
  'Ready requires confirmed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(32, 'ORD-005-READY-NO-PROCESSING', p_status => 'ready_for_claiming', p_processing_started_at => NULL, p_ready_at => '2026-01-01 00:03:00+00') $$,
  '23514',
  NULL::text,
  'Ready requires processing_started_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(33, 'ORD-005-READY-NO-READY', p_status => 'ready_for_claiming', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => NULL) $$,
  '23514',
  NULL::text,
  'Ready requires ready_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(45, 'ORD-005-READY-WITH-COMPLETED', p_status => 'ready_for_claiming', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:03:00+00', p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Ready rejects completed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(46, 'ORD-005-COMPLETED-NO-CONFIRMED', p_status => 'completed', p_confirmed_at => NULL, p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:03:00+00', p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Completed requires confirmed_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(47, 'ORD-005-COMPLETED-NO-PROCESSING', p_status => 'completed', p_processing_started_at => NULL, p_ready_at => '2026-01-01 00:03:00+00', p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Completed requires processing_started_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(48, 'ORD-005-COMPLETED-NO-READY', p_status => 'completed', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => NULL, p_completed_at => '2026-01-01 00:04:00+00') $$,
  '23514',
  NULL::text,
  'Completed requires ready_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(49, 'ORD-005-COMPLETED-NO-COMPLETED', p_status => 'completed', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:03:00+00', p_completed_at => NULL) $$,
  '23514',
  NULL::text,
  'Completed requires completed_at'
);

-- ============================================================
-- CHRONOLOGY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(35, 'ORD-005-CONFIRMED-BEFORE-CREATED', p_created_at => '2026-01-01 01:00:00+00', p_confirmed_at => '2026-01-01 00:59:00+00') $$,
  '23514',
  NULL::text,
  'confirmed_at cannot precede created_at'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(36, 'ORD-005-PROCESSING-BEFORE-CONFIRMED', p_status => 'processing', p_confirmed_at => '2026-01-01 00:02:00+00', p_processing_started_at => '2026-01-01 00:01:00+00') $$,
  '23514',
  NULL::text,
  'processing cannot precede confirmation'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(37, 'ORD-005-READY-BEFORE-PROCESSING', p_status => 'ready_for_claiming', p_processing_started_at => '2026-01-01 00:03:00+00', p_ready_at => '2026-01-01 00:02:00+00') $$,
  '23514',
  NULL::text,
  'ready_at cannot precede processing'
);

SELECT throws_ok(
  $$ SELECT pg_temp.insert_test_order(38, 'ORD-005-COMPLETED-BEFORE-READY', p_status => 'completed', p_processing_started_at => '2026-01-01 00:02:00+00', p_ready_at => '2026-01-01 00:04:00+00', p_completed_at => '2026-01-01 00:03:00+00') $$,
  '23514',
  NULL::text,
  'completed_at cannot precede ready_at'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id = (
      SELECT id
      FROM order_test_submissions
      WHERE seq = 1
    )
  $$,
  '23503',
  NULL::text,
  'referenced submission cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.guest_sessions
    WHERE id = (
      SELECT id
      FROM order_test_guests
      WHERE seq = 1
    )
  $$,
  '23503',
  NULL::text,
  'referenced guest session cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000050002'
  $$,
  '23503',
  NULL::text,
  'referenced customer cannot be deleted'
);

SELECT throws_ok(
  $$ DELETE FROM public.services WHERE code = 'bw_print' $$,
  '23503',
  NULL::text,
  'referenced service cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000050001'
  $$,
  '23503',
  NULL::text,
  'referenced branch cannot be deleted'
);

-- ============================================================
-- SNAPSHOT-SAFE UPDATED_AT BEHAVIOR
-- ============================================================

INSERT INTO public.orders (
  order_reference,
  submission_id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  queue_lane,
  quantity,
  total_pages,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  pricing_snapshot,
  created_at,
  confirmed_at,
  updated_at
)
VALUES (
  'ORD-005-UPDATED-AT',
  (
    SELECT id
    FROM order_test_submissions
    WHERE seq = 55
  ),
  '00000000-0000-0000-0000-000000050001',
  '00000000-0000-0000-0000-000000050002',
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  1,
  1,
  10.00,
  'Orders Regression Customer 005',
  'B&W Print',
  '{"source":"test_005","total":10.00}'::jsonb,
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:01:00+00',
  '2000-01-01 00:00:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE order_reference = 'ORD-005-UPDATED-AT'
  ),
  1::bigint,
  'exactly one dedicated updated_at fixture exists before update'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.orders
    WHERE order_reference = 'ORD-005-UPDATED-AT'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'dedicated fixture stores the explicit original updated_at value'
);

UPDATE public.orders
SET updated_at = '1999-01-01 00:00:00+00'
WHERE order_reference = 'ORD-005-UPDATED-AT';

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE order_reference = 'ORD-005-UPDATED-AT'
  ),
  1::bigint,
  'exactly one dedicated updated_at fixture exists after update'
);

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.orders
    WHERE order_reference = 'ORD-005-UPDATED-AT'
  ),
  'database trigger overrides the stale caller-supplied timestamp'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.orders
    WHERE order_reference = 'ORD-005-UPDATED-AT'
  ),
  'orders updated_at advances beyond the original stored value'
);

SELECT * FROM finish();

ROLLBACK;