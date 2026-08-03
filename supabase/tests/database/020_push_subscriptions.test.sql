BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.push_subscriptions') IS NOT NULL,
  'push_subscriptions table exists'
);

SELECT ok(
  to_regclass('public.profiles') IS NOT NULL,
  'profiles dependency exists'
);

SELECT ok(
  to_regprocedure('gen_random_uuid()') IS NOT NULL,
  'gen_random_uuid function exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- EXACT TEN-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_push_subscription_columns (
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

INSERT INTO expected_push_subscription_columns (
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
    'endpoint',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    4,
    'p256dh_key',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    5,
    'auth_key',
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
    'user_agent',
    'pg_catalog',
    'text',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    7,
    'is_active',
    'pg_catalog',
    'bool',
    'NO',
    true,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    8,
    'last_used_at',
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
  ),
  (
    10,
    'updated_at',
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
      AND table_name = 'push_subscriptions'
  ),
  10::bigint,
  'push_subscriptions has exactly ten columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'push_subscriptions'
  ),
  ARRAY[
    'id',
    'customer_id',
    'endpoint',
    'p256dh_key',
    'auth_key',
    'user_agent',
    'is_active',
    'last_used_at',
    'created_at',
    'updated_at'
  ]::text[],
  'push_subscriptions has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_push_subscription_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'push_subscriptions'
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
  10::bigint,
  'all push-subscription columns match the approved type, nullability, default-presence, identity, and generation contract'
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
      AND table_name = 'push_subscriptions'
      AND column_name = 'id'
  ),
  'id defaults exactly to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT lower(column_default) = 'true'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'push_subscriptions'
      AND column_name = 'is_active'
  ),
  'is_active defaults exactly to true'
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
      AND table_name = 'push_subscriptions'
      AND column_name = 'created_at'
  ),
  'created_at defaults exactly to now()'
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
      AND table_name = 'push_subscriptions'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults exactly to now()'
);

SELECT ok(
  (
    SELECT count(*) = 2
      AND bool_and(column_default IS NULL)
      AND bool_and(is_nullable = 'YES')
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'push_subscriptions'
      AND column_name IN (
        'user_agent',
        'last_used_at'
      )
  ),
  'user_agent and last_used_at are nullable and have no database defaults'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'push_subscriptions'
      AND column_name IN (
        'notification_id',
        'branch_id',
        'guest_session_id',
        'delivery_status',
        'delivery_attempts',
        'retry_count',
        'last_error',
        'deleted_at',
        'deactivated_at',
        'key_rotated_at'
      )
  ),
  'push_subscriptions has no unapproved notification, branch, guest, delivery, retry, error, deletion, deactivation, or rotation column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEY, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'push_subscriptions_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.push_subscriptions'::regclass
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
        'public.push_subscriptions'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'push_subscriptions has exactly one primary key'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'push_subscriptions_customer_fkey'
      AND constraint_record.contype = 'f'
      AND constraint_record.conrelid =
        'public.push_subscriptions'::regclass
      AND constraint_record.confrelid =
        'public.profiles'::regclass
      AND constraint_record.confdeltype = 'r'
      AND ARRAY(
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
      ) = ARRAY['customer_id']::text[]
      AND ARRAY(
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
      ) = ARRAY['id']::text[]
  ),
  'customer foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.push_subscriptions'::regclass
      AND contype = 'f'
  ),
  1::bigint,
  'push_subscriptions has exactly one foreign key'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'push_subscriptions_endpoint_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.push_subscriptions'::regclass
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
      ) = ARRAY['endpoint']::text[]
  ),
  'UNIQUE constraint is exactly endpoint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.push_subscriptions'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'push_subscriptions has exactly one separate UNIQUE constraint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.push_subscriptions'::regclass
      AND contype = 'c'
  ),
  0::bigint,
  'push_subscriptions has no unapproved CHECK constraint'
);
-- ============================================================
-- CONSTRAINT-BACKED INDEX CONTRACTS
--
-- Future approved security-supporting indexes remain allowed.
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
        'public.push_subscriptions'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'push_subscriptions_pkey'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = true
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'id'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND index_record.indpred IS NULL
  ),
  'primary-key index is exact, unique, ascending, valid, ready, live, nonpartial, and has no included columns'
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
        'public.push_subscriptions'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'push_subscriptions_endpoint_key'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'endpoint'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND index_record.indpred IS NULL
  ),
  'endpoint UNIQUE index is exact, ascending, valid, ready, live, nonpartial, and has no included columns'
);

-- ============================================================
-- REQUIRED BASIC UPDATED_AT TRIGGER
--
-- Later approved lifecycle and security triggers remain allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.push_subscriptions'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgname =
        'set_push_subscriptions_updated_at'
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
      AND trigger_record.tgtype = 19
      AND trigger_record.tgenabled = 'O'
  ),
  'push_subscriptions has the enabled row-level BEFORE UPDATE trigger using public.set_updated_at()'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Future target-table USER triggers are disabled only inside
-- this rolled-back transaction. The required timestamp trigger
-- is re-enabled for its isolated behavioral check.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- ============================================================

ALTER TABLE public.push_subscriptions
  DISABLE TRIGGER USER;

ALTER TABLE public.push_subscriptions
  ENABLE TRIGGER set_push_subscriptions_updated_at;

-- ============================================================
-- CONFLICT-SAFE REGISTERED-CUSTOMER FIXTURES
-- ============================================================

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
    '00000000-0000-0000-0000-000000200001',
    'authenticated',
    'authenticated',
    'swiftpress-push-customer-020@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000200002',
    'authenticated',
    'authenticated',
    'swiftpress-push-isolated-020@example.invalid',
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
          '00000000-0000-0000-0000-000000200001'
        AND email =
          'swiftpress-push-customer-020@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000200002'
        AND email =
          'swiftpress-push-isolated-020@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
  ),
  2::bigint,
  'auth-user prerequisites match their exact fabricated contracts'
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
    '00000000-0000-0000-0000-000000200001',
    'Push Subscription Customer 020',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000200002',
    'Push Subscription Isolated Customer 020',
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
          '00000000-0000-0000-0000-000000200001'
        AND full_name =
          'Push Subscription Customer 020'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000200002'
        AND full_name =
          'Push Subscription Isolated Customer 020'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
  ),
  2::bigint,
  'registered-customer profile prerequisites match their exact contracts'
);

-- All endpoint and key values below are fabricated,
-- nonfunctional structural-test placeholders.

INSERT INTO public.push_subscriptions (
  customer_id,
  endpoint,
  p256dh_key,
  auth_key,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000200001',
  'https://push-020-a.example.invalid/subscription',
  'synthetic-p256dh-key-020-a',
  'synthetic-auth-key-020-a',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

INSERT INTO public.push_subscriptions (
  customer_id,
  endpoint,
  p256dh_key,
  auth_key,
  user_agent,
  is_active,
  last_used_at,
  created_at,
  updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000200001',
    'https://push-020-b.example.invalid/subscription',
    'synthetic-p256dh-key-020-b',
    'synthetic-auth-key-020-b',
    'SwiftPress Structural Test Agent 020',
    false,
    '2026-01-06 03:00:00+00',
    '2026-01-06 02:00:00+00',
    '2026-01-06 03:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000200002',
    'https://push-020-isolated.example.invalid/subscription',
    'synthetic-p256dh-key-020-isolated',
    'synthetic-auth-key-020-isolated',
    NULL,
    true,
    NULL,
    DEFAULT,
    DEFAULT
  );

-- ============================================================
-- VALID STORAGE AND DEFAULT BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.push_subscriptions
    WHERE customer_id IN (
      '00000000-0000-0000-0000-000000200001',
      '00000000-0000-0000-0000-000000200002'
    )
  ),
  3::bigint,
  'valid fabricated push-subscription rows are stored'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
      AND user_agent IS NULL
      AND is_active = true
      AND last_used_at IS NULL
      AND created_at =
        '2000-01-01 00:00:00+00'::timestamptz
      AND updated_at =
        '2000-01-01 00:00:00+00'::timestamptz
    FROM public.push_subscriptions
    WHERE endpoint =
      'https://push-020-a.example.invalid/subscription'
  ),
  'UUID, nullable fields, active default, and supplied timestamps use the approved storage contract'
);

SELECT ok(
  (
    SELECT user_agent =
        'SwiftPress Structural Test Agent 020'
      AND is_active = false
      AND last_used_at =
        '2026-01-06 03:00:00+00'::timestamptz
    FROM public.push_subscriptions
    WHERE endpoint =
      'https://push-020-b.example.invalid/subscription'
  ),
  'optional user-agent, inactive state, and last-used timestamp are stored'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
      AND user_agent IS NULL
      AND is_active = true
      AND last_used_at IS NULL
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
    FROM public.push_subscriptions
    WHERE endpoint =
      'https://push-020-isolated.example.invalid/subscription'
  ),
  'UUID, active state, nullable fields, created_at, and updated_at use database defaults'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.push_subscriptions
    WHERE customer_id =
      '00000000-0000-0000-0000-000000200001'
  ),
  2::bigint,
  'one registered customer may retain multiple subscriptions with different endpoints'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.push_subscriptions
    WHERE endpoint =
      'https://push-020-a.example.invalid/subscription'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture initially stores its original timestamp'
);

UPDATE public.push_subscriptions
SET updated_at = '1999-01-01 00:00:00+00'
WHERE endpoint =
  'https://push-020-a.example.invalid/subscription';

SELECT ok(
  (
    SELECT customer_id =
        '00000000-0000-0000-0000-000000200001'
      AND endpoint =
        'https://push-020-a.example.invalid/subscription'
      AND p256dh_key =
        'synthetic-p256dh-key-020-a'
      AND auth_key =
        'synthetic-auth-key-020-a'
      AND user_agent IS NULL
      AND is_active = true
      AND last_used_at IS NULL
      AND created_at =
        '2000-01-01 00:00:00+00'::timestamptz
      AND updated_at >
        '2000-01-01 00:00:00+00'::timestamptz
    FROM public.push_subscriptions
    WHERE endpoint =
      'https://push-020-a.example.invalid/subscription'
  ),
  'updated_at trigger overrides a stale timestamp without changing any other stored field'
);
-- ============================================================
-- REQUIRED-FIELD REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      id,
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000200001',
      'https://null-id-020.example.invalid/subscription',
      'synthetic-p256dh-null-id-020',
      'synthetic-auth-null-id-020'
    )
  $$,
  '23502',
  NULL::text,
  'id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      NULL,
      'https://null-customer-020.example.invalid/subscription',
      'synthetic-p256dh-null-customer-020',
      'synthetic-auth-null-customer-020'
    )
  $$,
  '23502',
  NULL::text,
  'customer_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      NULL,
      'synthetic-p256dh-null-endpoint-020',
      'synthetic-auth-null-endpoint-020'
    )
  $$,
  '23502',
  NULL::text,
  'endpoint rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      'https://null-p256dh-020.example.invalid/subscription',
      NULL,
      'synthetic-auth-null-p256dh-020'
    )
  $$,
  '23502',
  NULL::text,
  'p256dh_key rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      'https://null-auth-020.example.invalid/subscription',
      'synthetic-p256dh-null-auth-020',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'auth_key rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key,
      is_active
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      'https://null-active-020.example.invalid/subscription',
      'synthetic-p256dh-null-active-020',
      'synthetic-auth-null-active-020',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'is_active rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      'https://null-created-020.example.invalid/subscription',
      'synthetic-p256dh-null-created-020',
      'synthetic-auth-null-created-020',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'created_at rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key,
      updated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000200001',
      'https://null-updated-020.example.invalid/subscription',
      'synthetic-p256dh-null-updated-020',
      'synthetic-auth-null-updated-020',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'updated_at rejects explicit null'
);

-- ============================================================
-- UNIQUE AND FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000200002',
      'https://push-020-a.example.invalid/subscription',
      'synthetic-p256dh-duplicate-020',
      'synthetic-auth-duplicate-020'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate endpoint is rejected across customers'
);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (
      customer_id,
      endpoint,
      p256dh_key,
      auth_key
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'https://unknown-customer-020.example.invalid/subscription',
      'synthetic-p256dh-unknown-customer-020',
      'synthetic-auth-unknown-customer-020'
    )
  $$,
  '23503',
  NULL::text,
  'unknown customer profile is rejected'
);

-- ============================================================
-- PARENT DELETE RESTRICTION
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000200002'
  $$,
  '23503',
  NULL::text,
  'customer profile referenced only by push_subscriptions cannot be deleted'
);

SELECT * FROM finish();

-- All fixtures, target-table mutations, and transaction-local
-- trigger-state changes are rolled back.
ROLLBACK;
