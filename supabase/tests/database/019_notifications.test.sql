BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.notifications') IS NOT NULL,
  'notifications table exists'
);

SELECT ok(
  to_regclass('public.profiles') IS NOT NULL,
  'profiles dependency exists'
);

SELECT ok(
  to_regclass('public.orders') IS NOT NULL,
  'orders dependency exists'
);

SELECT ok(
  to_regtype('public.notification_type') IS NOT NULL,
  'notification_type enum exists'
);

SELECT ok(
  to_regprocedure('gen_random_uuid()') IS NOT NULL,
  'gen_random_uuid function exists'
);

-- ============================================================
-- EXACT ENUM CONTRACT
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
      ON namespace_record.oid = type_record.typnamespace
    WHERE namespace_record.nspname = 'public'
      AND type_record.typname = 'notification_type'
  ),
  ARRAY[
    'confirmed',
    'ready_for_claiming',
    'completed',
    'processing'
  ]::text[],
  'notification_type contains exactly the approved labels'
);

-- ============================================================
-- EXACT NINE-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_notification_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  is_identity text NOT NULL,
  identity_generation text,
  is_generated text NOT NULL
) ON COMMIT DROP;

INSERT INTO expected_notification_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  is_identity,
  identity_generation,
  is_generated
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
    NULL,
    'NEVER'
  ),
  (
    2,
    'customer_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    3,
    'order_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    4,
    'type',
    'public',
    'notification_type',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    5,
    'title',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    6,
    'body',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    7,
    'data',
    'pg_catalog',
    'jsonb',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    8,
    'read_at',
    'pg_catalog',
    'timestamptz',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    9,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER'
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
  ),
  9::bigint,
  'notifications has exactly nine columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
  ),
  ARRAY[
    'id',
    'customer_id',
    'order_id',
    'type',
    'title',
    'body',
    'data',
    'read_at',
    'created_at'
  ]::text[],
  'notifications has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_notification_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'notifications'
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
  ),
  9::bigint,
  'all notification columns match the approved type, nullability, default-presence, identity, and generation contract'
);

SELECT ok(
  (
    SELECT regexp_replace(
      replace(
        replace(
          lower(column_default),
          'extensions.',
          ''
        ),
        'pg_catalog.',
        ''
      ),
      '[[:space:]]',
      '',
      'g'
    ) = 'gen_random_uuid()'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
      AND column_name = 'id'
  ),
  'id defaults exactly to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT regexp_replace(
      lower(column_default),
      '[[:space:]]',
      '',
      'g'
    ) = '''{}''::jsonb'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
      AND column_name = 'data'
  ),
  'data defaults exactly to an empty jsonb object'
);

SELECT ok(
  (
    SELECT replace(
      lower(column_default),
      'pg_catalog.',
      ''
    ) = 'now()'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
      AND column_name = 'created_at'
  ),
  'created_at defaults exactly to now()'
);

SELECT ok(
  (
    SELECT count(*) = 2
      AND bool_and(column_default IS NULL)
      AND bool_and(is_nullable = 'YES')
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
      AND column_name IN (
        'order_id',
        'read_at'
      )
  ),
  'order_id and read_at are nullable and have no database default'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'notifications'
      AND column_name IN (
        'updated_at',
        'branch_id',
        'guest_session_id',
        'push_subscription_id',
        'delivered_at',
        'expires_at'
      )
  ),
  'notifications has no unapproved update, branch, guest, push-delivery, or expiry column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEYS, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'notifications_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.notifications'::regclass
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
        'public.notifications'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'notifications has exactly one primary key'
);

CREATE TEMP VIEW notifications_fk_catalog AS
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
    'public.notifications'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM notifications_fk_catalog
    WHERE conname =
        'notifications_customer_fkey'
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['customer_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'customer foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM notifications_fk_catalog
    WHERE conname =
        'notifications_order_fkey'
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

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.notifications'::regclass
      AND contype = 'f'
  ),
  2::bigint,
  'notifications has exactly two foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.notifications'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'notifications has no unapproved separate UNIQUE constraint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.notifications'::regclass
      AND contype = 'c'
  ),
  0::bigint,
  'notifications has no unapproved CHECK constraint'
);

-- ============================================================
-- REQUIRED INDEX CONTRACT
--
-- Later approved security-supporting indexes remain allowed.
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
        'public.notifications'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'notifications_customer_unread_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 3
      AND index_record.indnatts = 3
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'customer_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'read_at'
      AND pg_get_indexdef(
        index_record.indexrelid,
        3,
        true
      ) = 'created_at'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND (
        index_record.indoption[1] & 1
      ) = 0
      AND (
        index_record.indoption[2] & 1
      ) = 1
      AND index_record.indpred IS NULL
  ),
  'customer/read/created index is exact, descending only on created_at, valid, ready, live, nonpartial, and has no included columns'
);
-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Future approved user-defined triggers are disabled only inside
-- this rolled-back transaction. Internal FK triggers stay active.
-- The test does not UPDATE or DELETE a notifications row.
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

ALTER TABLE public.notifications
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
      AND display_name = 'B&W Print'
      AND is_active = true
      AND allows_registered_orders = true
      AND allows_walk_in_orders = true
      AND requires_afa = true
      AND maximum_files = 10
      AND queue_lane = 'standard'
      AND estimate_mode = 'queue_based'
  ),
  1::bigint,
  'B&W Print prerequisite matches the required order-fixture contract'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000190001',
  'Notification Regression Branch 019',
  'Notification Regression Address 019',
  true
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
        '00000000-0000-0000-0000-000000190001'
      AND name =
        'Notification Regression Branch 019'
      AND address =
        'Notification Regression Address 019'
      AND is_active = true
  ),
  1::bigint,
  'branch prerequisite matches its exact contract'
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
VALUES
  (
    '00000000-0000-0000-0000-000000190002',
    'authenticated',
    'authenticated',
    'swiftpress-notification-customer-019@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000190003',
    'authenticated',
    'authenticated',
    'swiftpress-notification-isolated-019@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM auth.users
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000190002'
        AND email =
          'swiftpress-notification-customer-019@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000190003'
        AND email =
          'swiftpress-notification-isolated-019@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
  ),
  2::bigint,
  'auth-user prerequisites match their exact contracts'
);

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000190002',
    'Notification Customer 019',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000190003',
    'Notification Isolated Customer 019',
    'customer',
    NULL,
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
          '00000000-0000-0000-0000-000000190002'
        AND full_name =
          'Notification Customer 019'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000190003'
        AND full_name =
          'Notification Isolated Customer 019'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
  ),
  2::bigint,
  'registered customer prerequisites match their exact profile contracts'
);

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  guest_session_id,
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
VALUES (
  '00000000-0000-0000-0000-000000190101',
  '00000000-0000-0000-0000-000000190001',
  '00000000-0000-0000-0000-000000190002',
  NULL,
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
  '{"source":"notifications_test_019"}'::jsonb,
  '2026-01-05 00:00:00+00',
  '2026-01-05 00:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id =
        '00000000-0000-0000-0000-000000190101'
      AND branch_id =
        '00000000-0000-0000-0000-000000190001'
      AND customer_id =
        '00000000-0000-0000-0000-000000190002'
      AND guest_session_id IS NULL
      AND service_code = 'bw_print'
      AND order_type = 'registered'
      AND status = 'converted'
      AND total_amount = 10.00
  ),
  1::bigint,
  'registered submission prerequisite matches the exact ownership and service contract'
);

INSERT INTO public.orders (
  id,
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
  customer_display_name_snapshot,
  service_display_name_snapshot,
  pricing_snapshot,
  confirmed_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000190201',
  'NOTIFICATION-ORDER-019-001',
  '00000000-0000-0000-0000-000000190101',
  '00000000-0000-0000-0000-000000190001',
  '00000000-0000-0000-0000-000000190002',
  NULL,
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  1,
  'a4',
  1,
  10.00,
  'Notification Customer 019',
  'B&W Print',
  '{"source":"notifications_test_019"}'::jsonb,
  '2026-01-05 01:00:00+00',
  '2026-01-05 00:30:00+00',
  '2026-01-05 01:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE id =
        '00000000-0000-0000-0000-000000190201'
      AND order_reference =
        'NOTIFICATION-ORDER-019-001'
      AND submission_id =
        '00000000-0000-0000-0000-000000190101'
      AND branch_id =
        '00000000-0000-0000-0000-000000190001'
      AND customer_id =
        '00000000-0000-0000-0000-000000190002'
      AND guest_session_id IS NULL
      AND service_code = 'bw_print'
      AND order_type = 'registered'
      AND status = 'confirmed'
      AND queue_lane = 'standard'
  ),
  1::bigint,
  'registered confirmed order prerequisite matches its exact ownership, branch, service, lane, and status contract'
);

-- ============================================================
-- VALID NOTIFICATION STORAGE
--
-- The orderless rows below prove only that order_id is nullable.
-- They do not define which future workflow events may omit it.
-- ============================================================

INSERT INTO public.notifications (
  customer_id,
  order_id,
  type,
  title,
  body,
  data,
  read_at,
  created_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000190002',
    '00000000-0000-0000-0000-000000190201',
    'confirmed',
    'Order confirmed',
    'Your order has been confirmed.',
    '{"source":"notifications_test_019","event":"confirmed"}'::jsonb,
    NULL,
    '2026-01-05 01:01:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000190002',
    '00000000-0000-0000-0000-000000190201',
    'ready_for_claiming',
    'Order ready',
    'Your order is ready for claiming.',
    '{"source":"notifications_test_019","event":"ready_for_claiming"}'::jsonb,
    '2026-01-05 03:30:00+00',
    '2026-01-05 03:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000190002',
    NULL,
    'completed',
    'Structural orderless notification',
    'This row verifies the approved nullable order reference.',
    '{"source":"notifications_test_019","purpose":"nullable_order"}'::jsonb,
    NULL,
    '2026-01-05 04:00:00+00'
  );

INSERT INTO public.notifications (
  customer_id,
  order_id,
  type,
  title,
  body
)
VALUES (
  '00000000-0000-0000-0000-000000190003',
  NULL,
  'confirmed',
  'Defaulted structural notification',
  'This row verifies database-generated defaults.'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.notifications
    WHERE customer_id IN (
      '00000000-0000-0000-0000-000000190002',
      '00000000-0000-0000-0000-000000190003'
    )
  ),
  4::bigint,
  'valid registered-customer notification rows are stored'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.notifications
    WHERE customer_id =
        '00000000-0000-0000-0000-000000190002'
      AND order_id =
        '00000000-0000-0000-0000-000000190201'
      AND type = 'confirmed'
      AND title = 'Order confirmed'
      AND read_at IS NULL
  ),
  1::bigint,
  'confirmed notification may reference an existing registered order'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.notifications
    WHERE customer_id =
        '00000000-0000-0000-0000-000000190002'
      AND order_id =
        '00000000-0000-0000-0000-000000190201'
      AND type = 'ready_for_claiming'
      AND read_at =
        '2026-01-05 03:30:00+00'::timestamptz
  ),
  1::bigint,
  'ready_for_claiming notification stores a non-null read_at value'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.notifications
    WHERE customer_id =
        '00000000-0000-0000-0000-000000190002'
      AND order_id IS NULL
      AND type = 'completed'
  ),
  1::bigint,
  'notification storage accepts the approved nullable order_id'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
      AND data = '{}'::jsonb
      AND read_at IS NULL
      AND created_at IS NOT NULL
    FROM public.notifications
    WHERE customer_id =
        '00000000-0000-0000-0000-000000190003'
      AND title =
        'Defaulted structural notification'
  ),
  'id, data, read_at, and created_at use the approved database defaults'
);

SELECT ok(
  (
    SELECT count(*) = 4
      AND count(DISTINCT id) = 4
    FROM public.notifications
    WHERE customer_id IN (
      '00000000-0000-0000-0000-000000190002',
      '00000000-0000-0000-0000-000000190003'
    )
  ),
  'generated notification UUID values are present and distinct'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.notifications
    WHERE customer_id =
      '00000000-0000-0000-0000-000000190002'
  ),
  3::bigint,
  'one registered customer may retain multiple notification rows'
);

SELECT ok(
  (
    SELECT count(*) FILTER (
      WHERE read_at IS NULL
    ) = 3
      AND count(*) FILTER (
        WHERE read_at IS NOT NULL
      ) = 1
    FROM public.notifications
    WHERE customer_id IN (
      '00000000-0000-0000-0000-000000190002',
      '00000000-0000-0000-0000-000000190003'
    )
  ),
  'notifications store both unread and read timestamp states'
);
-- ============================================================
-- REQUIRED-FIELD REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      id,
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000190002',
      NULL,
      'confirmed',
      'Null id',
      'Null id must fail.'
    )
  $$,
  '23502',
  NULL::text,
  'id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      NULL,
      NULL,
      'confirmed',
      'Null customer',
      'Null customer must fail.'
    )
  $$,
  '23502',
  NULL::text,
  'customer_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      NULL,
      NULL,
      'Null type',
      'Null type must fail.'
    )
  $$,
  '23502',
  NULL::text,
  'type rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      NULL,
      'confirmed',
      NULL,
      'Null title must fail.'
    )
  $$,
  '23502',
  NULL::text,
  'title rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      NULL,
      'confirmed',
      'Null body',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'body rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body,
      data
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      NULL,
      'confirmed',
      'Null data',
      'Null data must fail.',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'data rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      NULL,
      'confirmed',
      'Null created time',
      'Null created_at must fail.',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'created_at rejects explicit null'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      NULL,
      'confirmed',
      'Unknown customer',
      'Unknown customer must fail.'
    )
  $$,
  '23503',
  NULL::text,
  'unknown customer is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.notifications (
      customer_id,
      order_id,
      type,
      title,
      body
    )
    VALUES (
      '00000000-0000-0000-0000-000000190002',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'confirmed',
      'Unknown order',
      'Unknown order must fail.'
    )
  $$,
  '23503',
  NULL::text,
  'unknown non-null order is rejected'
);

-- ============================================================
-- PARENT DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000190201'
  $$,
  '23503',
  NULL::text,
  'order referenced by notifications cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000190003'
  $$,
  '23503',
  NULL::text,
  'customer profile referenced only by notifications cannot be deleted'
);

SELECT * FROM finish();

ROLLBACK;
