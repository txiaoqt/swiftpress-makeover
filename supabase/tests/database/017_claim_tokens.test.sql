BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.claim_tokens') IS NOT NULL,
  'claim_tokens table exists'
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
  to_regtype('public.claim_token_status') IS NOT NULL,
  'claim_token_status enum exists'
);

SELECT ok(
  to_regtype(
    'public.claim_token_invalidation_reason'
  ) IS NOT NULL,
  'claim_token_invalidation_reason enum exists'
);

SELECT ok(
  to_regprocedure('gen_random_uuid()') IS NOT NULL,
  'gen_random_uuid dependency exists'
);

-- ============================================================
-- EXACT ENUM CONTRACTS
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
      AND type_record.typname = 'claim_token_status'
  ),
  ARRAY[
    'active',
    'invalidated'
  ]::text[],
  'claim_token_status contains exactly the approved labels'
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
      AND type_record.typname =
        'claim_token_invalidation_reason'
  ),
  ARRAY[
    'regenerated',
    'order_completed'
  ]::text[],
  'claim_token_invalidation_reason contains exactly the approved labels'
);

-- ============================================================
-- EXACT 12-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_claim_token_columns (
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

INSERT INTO expected_claim_token_columns (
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
    'generation_number',
    'pg_catalog',
    'int2',
    'NO',
    false,
    'NO',
    'NEVER',
    16,
    0
  ),
  (
    4,
    'status',
    'public',
    'claim_token_status',
    'NO',
    true,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    5,
    'token_hash',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    6,
    'encrypted_token',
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
    7,
    'token_fingerprint',
    'pg_catalog',
    'text',
    'NO',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    8,
    'generated_by',
    'pg_catalog',
    'uuid',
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
    'invalidated_at',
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
    11,
    'invalidation_reason',
    'public',
    'claim_token_invalidation_reason',
    'YES',
    false,
    'NO',
    'NEVER',
    NULL,
    NULL
  ),
  (
    12,
    'invalidated_by',
    'pg_catalog',
    'uuid',
    'YES',
    false,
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
      AND table_name = 'claim_tokens'
  ),
  12::bigint,
  'claim_tokens has exactly 12 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'claim_tokens'
  ),
  ARRAY[
    'id',
    'order_id',
    'generation_number',
    'status',
    'token_hash',
    'encrypted_token',
    'token_fingerprint',
    'generated_by',
    'created_at',
    'invalidated_at',
    'invalidation_reason',
    'invalidated_by'
  ]::text[],
  'claim_tokens has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_claim_token_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'claim_tokens'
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
      AND actual.is_generated =
        expected.is_generated
      AND actual.numeric_precision
        IS NOT DISTINCT FROM
          expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM
          expected.numeric_scale
  ),
  12::bigint,
  'all claim-token columns match the approved type, nullability, default-presence, identity, generation, and numeric contract'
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
      AND table_name = 'claim_tokens'
      AND column_name = 'id'
  ),
  'id defaults exactly to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT replace(
      lower(column_default),
      'public.',
      ''
    ) = '''active''::claim_token_status'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'claim_tokens'
      AND column_name = 'status'
  ),
  'status defaults exactly to active'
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
      AND table_name = 'claim_tokens'
      AND column_name = 'created_at'
  ),
  'created_at defaults exactly to now()'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'claim_tokens'
      AND column_name IN (
        'updated_at',
        'expires_at',
        'raw_token',
        'qr_token',
        'pin'
      )
  ),
  'claim_tokens has no unapproved update, expiration, raw-token, QR-token, or PIN column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEYS, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'claim_tokens_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.claim_tokens'::regclass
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
        'public.claim_tokens'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'claim_tokens has exactly one primary key'
);

CREATE TEMP VIEW claim_tokens_fk_catalog AS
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
    'public.claim_tokens'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM claim_tokens_fk_catalog
    WHERE conname =
        'claim_tokens_order_fkey'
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
    FROM claim_tokens_fk_catalog
    WHERE conname =
        'claim_tokens_generated_by_fkey'
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['generated_by']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'generated_by foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM claim_tokens_fk_catalog
    WHERE conname =
        'claim_tokens_invalidated_by_fkey'
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['invalidated_by']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'invalidated_by foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.claim_tokens'::regclass
      AND contype = 'f'
  ),
  3::bigint,
  'claim_tokens has exactly three foreign keys'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'claim_tokens_order_generation_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.claim_tokens'::regclass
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
        'order_id',
        'generation_number'
      ]::text[]
  ),
  'order and generation number have the exact approved UNIQUE constraint'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.claim_tokens'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'claim_tokens has exactly one separate UNIQUE constraint'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.claim_tokens'::regclass
      AND contype = 'c'
      AND conname =
        'claim_tokens_generation_number_check'
  ),
  'positive generation-number CHECK exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.claim_tokens'::regclass
      AND contype = 'c'
      AND conname =
        'claim_tokens_state_check'
  ),
  'active and invalidated state CHECK exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.claim_tokens'::regclass
      AND contype = 'c'
  ),
  2::bigint,
  'claim_tokens has exactly the two approved CHECK constraints'
);

SELECT ok(
  (
    SELECT array_agg(
      attribute_record.attname::text
      ORDER BY attribute_record.attname
    )
    FROM pg_constraint AS constraint_record
    CROSS JOIN LATERAL unnest(
      constraint_record.conkey
    ) AS key_record(attnum)
    JOIN pg_attribute AS attribute_record
      ON attribute_record.attrelid =
        constraint_record.conrelid
      AND attribute_record.attnum =
        key_record.attnum
    WHERE constraint_record.conrelid =
        'public.claim_tokens'::regclass
      AND constraint_record.conname =
        'claim_tokens_generation_number_check'
      AND constraint_record.contype = 'c'
  ) = ARRAY[
    'generation_number'
  ]::text[]
  AND
  (
    SELECT array_agg(
      attribute_record.attname::text
      ORDER BY attribute_record.attname
    )
    FROM pg_constraint AS constraint_record
    CROSS JOIN LATERAL unnest(
      constraint_record.conkey
    ) AS key_record(attnum)
    JOIN pg_attribute AS attribute_record
      ON attribute_record.attrelid =
        constraint_record.conrelid
      AND attribute_record.attnum =
        key_record.attnum
    WHERE constraint_record.conrelid =
        'public.claim_tokens'::regclass
      AND constraint_record.conname =
        'claim_tokens_state_check'
      AND constraint_record.contype = 'c'
  ) = ARRAY[
    'encrypted_token',
    'invalidated_at',
    'invalidation_reason',
    'status'
  ]::text[],
  'claim-token CHECK constraints reference exactly the approved columns'
);

-- ============================================================
-- REQUIRED INDEX CONTRACTS
--
-- Later approved indexes remain allowed. These assertions verify
-- the exact definitions of the two required named indexes.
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
        'public.claim_tokens'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'one_active_claim_token_per_order_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'order_id'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND index_record.indpred IS NOT NULL
      AND regexp_replace(
        replace(
          lower(
            pg_get_expr(
              index_record.indpred,
              index_record.indrelid
            )
          ),
          'public.',
          ''
        ),
        '[[:space:]()]',
        '',
        'g'
      ) = 'status=''active''::claim_token_status'
  ),
  'single-active-token partial unique index is exact, ascending, valid, ready, live, and has no included columns'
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
        'public.claim_tokens'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'claim_tokens_order_generation_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND index_record.indnatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'order_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'generation_number'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND (
        index_record.indoption[1] & 1
      ) = 1
      AND index_record.indpred IS NULL
  ),
  'order and generation index is exact, descending on generation, valid, ready, live, nonpartial, and has no included columns'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Later migrations may add direct-write protection, token-state
-- validation, RLS-supporting, or lifecycle triggers.
--
-- User-defined triggers are disabled only inside this rolled-
-- back transaction. PostgreSQL internal foreign-key triggers
-- remain enabled.
--
-- The test never updates or deletes a claim_tokens row.
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.profiles
  DISABLE TRIGGER USER;

ALTER TABLE public.services
  DISABLE TRIGGER USER;

ALTER TABLE public.guest_sessions
  DISABLE TRIGGER USER;

ALTER TABLE public.order_submissions
  DISABLE TRIGGER USER;

ALTER TABLE public.orders
  DISABLE TRIGGER USER;

ALTER TABLE public.claim_tokens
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
  '00000000-0000-0000-0000-000000170001',
  'Claim Token Regression Branch 017',
  'Claim Token Regression Address 017',
  true
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
        '00000000-0000-0000-0000-000000170001'
      AND name =
        'Claim Token Regression Branch 017'
      AND address =
        'Claim Token Regression Address 017'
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
    '00000000-0000-0000-0000-000000170002',
    'authenticated',
    'authenticated',
    'swiftpress-claim-customer-017@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000170003',
    'authenticated',
    'authenticated',
    'swiftpress-claim-admin-017@example.invalid',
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
          '00000000-0000-0000-0000-000000170002'
        AND email =
          'swiftpress-claim-customer-017@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000170003'
        AND email =
          'swiftpress-claim-admin-017@example.invalid'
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
    '00000000-0000-0000-0000-000000170002',
    'Claim Token Customer 017',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000170003',
    'Claim Token Branch Admin 017',
    'branch_admin',
    '00000000-0000-0000-0000-000000170001',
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
          '00000000-0000-0000-0000-000000170002'
        AND full_name =
          'Claim Token Customer 017'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000170003'
        AND full_name =
          'Claim Token Branch Admin 017'
        AND role = 'branch_admin'
        AND branch_id =
          '00000000-0000-0000-0000-000000170001'
        AND is_active = true
      )
  ),
  2::bigint,
  'customer and Branch Admin prerequisites match the exact actor contract'
);

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash,
  status,
  submission_expires_at,
  anchored_at,
  fallback_expires_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000170010',
  '00000000-0000-0000-0000-000000170001',
  'structural_guest_access_hash_017',
  'anchored',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:15:00+00',
  '2026-01-04 00:15:00+00',
  '2026-01-01 00:00:00+00',
  '2026-01-01 00:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.guest_sessions
    WHERE id =
        '00000000-0000-0000-0000-000000170010'
      AND branch_id =
        '00000000-0000-0000-0000-000000170001'
      AND access_token_hash =
        'structural_guest_access_hash_017'
      AND status = 'anchored'
      AND anchored_at =
        '2026-01-01 00:15:00+00'::timestamptz
      AND fallback_expires_at =
        '2026-01-04 00:15:00+00'::timestamptz
      AND terminated_at IS NULL
      AND termination_reason IS NULL
      AND sanitized_at IS NULL
  ),
  1::bigint,
  'anchored guest-session prerequisite matches its exact contract'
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
VALUES
  (
    '00000000-0000-0000-0000-000000170101',
    '00000000-0000-0000-0000-000000170001',
    '00000000-0000-0000-0000-000000170002',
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
    '{"source":"claim_tokens_test_017","order_type":"registered"}'::jsonb,
    '2026-01-02 00:00:00+00',
    '2026-01-02 00:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000170102',
    '00000000-0000-0000-0000-000000170001',
    NULL,
    '00000000-0000-0000-0000-000000170010',
    'bw_print',
    'walk_in',
    'converted',
    'a4',
    1,
    1,
    20.00,
    0.00,
    0.00,
    20.00,
    '{"source":"claim_tokens_test_017","order_type":"walk_in"}'::jsonb,
    '2026-01-03 00:00:00+00',
    '2026-01-03 00:00:00+00'
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000170101'
        AND customer_id =
          '00000000-0000-0000-0000-000000170002'
        AND guest_session_id IS NULL
        AND order_type = 'registered'
        AND status = 'converted'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000170102'
        AND customer_id IS NULL
        AND guest_session_id =
          '00000000-0000-0000-0000-000000170010'
        AND order_type = 'walk_in'
        AND status = 'converted'
      )
  ),
  2::bigint,
  'registered and walk-in submission prerequisites match the exact ownership contract'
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
  processing_started_at,
  ready_at,
  completed_at,
  created_at,
  updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000170201',
    'CLAIM-TOKEN-ORDER-017-001',
    '00000000-0000-0000-0000-000000170101',
    '00000000-0000-0000-0000-000000170001',
    '00000000-0000-0000-0000-000000170002',
    NULL,
    'bw_print',
    'registered',
    'ready_for_claiming',
    'standard',
    1,
    'a4',
    1,
    10.00,
    'Claim Token Customer 017',
    'B&W Print',
    '{"source":"claim_tokens_test_017","order_type":"registered"}'::jsonb,
    '2026-01-02 01:00:00+00',
    '2026-01-02 02:00:00+00',
    '2026-01-02 03:00:00+00',
    NULL,
    '2026-01-02 00:00:00+00',
    '2026-01-02 03:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000170202',
    'CLAIM-TOKEN-ORDER-017-002',
    '00000000-0000-0000-0000-000000170102',
    '00000000-0000-0000-0000-000000170001',
    NULL,
    '00000000-0000-0000-0000-000000170010',
    'bw_print',
    'walk_in',
    'ready_for_claiming',
    'standard',
    1,
    'a4',
    1,
    20.00,
    'Walk-in Customer 017',
    'B&W Print',
    '{"source":"claim_tokens_test_017","order_type":"walk_in"}'::jsonb,
    '2026-01-03 01:00:00+00',
    '2026-01-03 02:00:00+00',
    '2026-01-03 03:00:00+00',
    NULL,
    '2026-01-03 00:00:00+00',
    '2026-01-03 03:00:00+00'
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000170201'
        AND branch_id =
          '00000000-0000-0000-0000-000000170001'
        AND customer_id =
          '00000000-0000-0000-0000-000000170002'
        AND guest_session_id IS NULL
        AND service_code = 'bw_print'
        AND order_type = 'registered'
        AND status = 'ready_for_claiming'
        AND queue_lane = 'standard'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000170202'
        AND branch_id =
          '00000000-0000-0000-0000-000000170001'
        AND customer_id IS NULL
        AND guest_session_id =
          '00000000-0000-0000-0000-000000170010'
        AND service_code = 'bw_print'
        AND order_type = 'walk_in'
        AND status = 'ready_for_claiming'
        AND queue_lane = 'standard'
      )
  ),
  2::bigint,
  'registered and walk-in orders match the exact Ready for Claiming ownership contract'
);

-- The following values are structural-test placeholders only.
-- No hashing, encryption, or fingerprint algorithm is implied.

INSERT INTO public.claim_tokens (
  order_id,
  generation_number,
  status,
  token_hash,
  encrypted_token,
  token_fingerprint,
  generated_by,
  created_at,
  invalidated_at,
  invalidation_reason,
  invalidated_by
)
VALUES
  (
    '00000000-0000-0000-0000-000000170201',
    1,
    'invalidated',
    'structural_hash_registered_g1_017',
    NULL,
    'structural_fingerprint_registered_g1_017',
    '00000000-0000-0000-0000-000000170003',
    '2026-01-02 03:00:00+00',
    '2026-01-02 03:10:00+00',
    'regenerated',
    '00000000-0000-0000-0000-000000170003'
  ),
  (
    '00000000-0000-0000-0000-000000170201',
    2,
    'invalidated',
    'structural_hash_registered_g2_017',
    NULL,
    'structural_fingerprint_registered_g2_017',
    '00000000-0000-0000-0000-000000170003',
    '2026-01-02 03:10:00+00',
    '2026-01-02 03:20:00+00',
    'regenerated',
    '00000000-0000-0000-0000-000000170003'
  );

INSERT INTO public.claim_tokens (
  order_id,
  generation_number,
  token_hash,
  encrypted_token,
  token_fingerprint,
  generated_by
)
VALUES
  (
    '00000000-0000-0000-0000-000000170201',
    3,
    'structural_hash_registered_g3_017',
    'structural_encrypted_registered_g3_017',
    'structural_fingerprint_registered_g3_017',
    '00000000-0000-0000-0000-000000170003'
  ),
  (
    '00000000-0000-0000-0000-000000170202',
    1,
    'structural_hash_walk_in_g1_017',
    'structural_encrypted_walk_in_g1_017',
    'structural_fingerprint_walk_in_g1_017',
    '00000000-0000-0000-0000-000000170003'
  );

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.claim_tokens
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000170201',
      '00000000-0000-0000-0000-000000170202'
    )
  ),
  4::bigint,
  'valid registered and walk-in token generations are stored'
);

SELECT is(
  (
    SELECT array_agg(
      generation_number
      ORDER BY generation_number
    )
    FROM public.claim_tokens
    WHERE order_id =
      '00000000-0000-0000-0000-000000170201'
  ),
  ARRAY[1, 2, 3]::smallint[],
  'one order stores multiple distinct positive generations'
);

SELECT is(
  (
    SELECT array_agg(
      status::text
      ORDER BY generation_number
    )
    FROM public.claim_tokens
    WHERE order_id =
      '00000000-0000-0000-0000-000000170201'
  ),
  ARRAY[
    'invalidated',
    'invalidated',
    'active'
  ]::text[],
  'registered fixture stores invalidated history plus one active generation'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.claim_tokens
    WHERE order_id =
        '00000000-0000-0000-0000-000000170201'
      AND status = 'invalidated'
      AND encrypted_token IS NULL
      AND invalidated_at IS NOT NULL
      AND invalidation_reason = 'regenerated'
  ),
  2::bigint,
  'multiple invalidated generations preserve the approved invalidated state'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.claim_tokens
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000170201',
      '00000000-0000-0000-0000-000000170202'
    )
      AND status = 'active'
      AND encrypted_token IS NOT NULL
      AND invalidated_at IS NULL
      AND invalidation_reason IS NULL
  ),
  2::bigint,
  'active registered and walk-in generations preserve the approved active state'
);

SELECT ok(
  (
    SELECT status = 'active'
      AND created_at IS NOT NULL
      AND id IS NOT NULL
      AND id <>
        '00000000-0000-0000-0000-000000000000'
    FROM public.claim_tokens
    WHERE order_id =
        '00000000-0000-0000-0000-000000170202'
      AND generation_number = 1
  ),
  'default status, UUID, and creation timestamp are database generated'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.claim_tokens
    WHERE order_id =
      '00000000-0000-0000-0000-000000170202'
  ),
  1::bigint,
  'walk-in order uses the same claim-token generation structure'
);

-- ============================================================
-- REQUIRED-FIELD REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      NULL,
      1,
      'required_order_hash_017',
      'required_order_cipher_017',
      'required_order_fingerprint_017'
    )
  $$,
  '23502',
  NULL::text,
  'order_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      NULL,
      'required_generation_hash_017',
      'required_generation_cipher_017',
      'required_generation_fingerprint_017'
    )
  $$,
  '23502',
  NULL::text,
  'generation_number rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      NULL,
      'required_status_hash_017',
      'required_status_cipher_017',
      'required_status_fingerprint_017'
    )
  $$,
  '23502',
  NULL::text,
  'status rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      NULL,
      NULL,
      'required_hash_fingerprint_017',
      now(),
      'regenerated'
    )
  $$,
  '23502',
  NULL::text,
  'token_hash rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'required_fingerprint_hash_017',
      NULL,
      NULL,
      now(),
      'regenerated'
    )
  $$,
  '23502',
  NULL::text,
  'token_fingerprint rejects null'
);

-- ============================================================
-- POSITIVE-GENERATION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      0,
      'invalidated',
      'zero_generation_hash_017',
      NULL,
      'zero_generation_fingerprint_017',
      now(),
      'regenerated'
    )
  $$,
  '23514',
  NULL::text,
  'generation number zero is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      -1,
      'invalidated',
      'negative_generation_hash_017',
      NULL,
      'negative_generation_fingerprint_017',
      now(),
      'regenerated'
    )
  $$,
  '23514',
  NULL::text,
  'negative generation numbers are rejected'
);

-- ============================================================
-- ACTIVE-STATE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'active',
      'active_missing_cipher_hash_017',
      NULL,
      'active_missing_cipher_fingerprint_017'
    )
  $$,
  '23514',
  NULL::text,
  'active token requires encrypted_token'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'active',
      'active_with_time_hash_017',
      'active_with_time_cipher_017',
      'active_with_time_fingerprint_017',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'active token rejects invalidated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'active',
      'active_with_reason_hash_017',
      'active_with_reason_cipher_017',
      'active_with_reason_fingerprint_017',
      'regenerated'
    )
  $$,
  '23514',
  NULL::text,
  'active token rejects invalidation_reason'
);

-- ============================================================
-- INVALIDATED-STATE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'invalidated_with_cipher_hash_017',
      'invalidated_with_cipher_017',
      'invalidated_with_cipher_fingerprint_017',
      now(),
      'regenerated'
    )
  $$,
  '23514',
  NULL::text,
  'invalidated token rejects encrypted_token'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'invalidated_missing_time_hash_017',
      NULL,
      'invalidated_missing_time_fingerprint_017',
      'regenerated'
    )
  $$,
  '23514',
  NULL::text,
  'invalidated token requires invalidated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'invalidated_missing_reason_hash_017',
      NULL,
      'invalidated_missing_reason_fingerprint_017',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'invalidated token requires invalidation_reason'
);

-- ============================================================
-- UNIQUENESS REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170201',
      3,
      'invalidated',
      'duplicate_generation_hash_017',
      NULL,
      'duplicate_generation_fingerprint_017',
      now(),
      'regenerated'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate generation number for one order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000170201',
      4,
      'second_active_hash_017',
      'second_active_cipher_017',
      'second_active_fingerprint_017'
    )
  $$,
  '23505',
  NULL::text,
  'a second active generation for one order is rejected'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      token_hash,
      encrypted_token,
      token_fingerprint
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      1,
      'unknown_order_hash_017',
      'unknown_order_cipher_017',
      'unknown_order_fingerprint_017'
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      generated_by,
      invalidated_at,
      invalidation_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'unknown_generator_hash_017',
      NULL,
      'unknown_generator_fingerprint_017',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      now(),
      'regenerated'
    )
  $$,
  '23503',
  NULL::text,
  'unknown generated_by profile is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.claim_tokens (
      order_id,
      generation_number,
      status,
      token_hash,
      encrypted_token,
      token_fingerprint,
      invalidated_at,
      invalidation_reason,
      invalidated_by
    )
    VALUES (
      '00000000-0000-0000-0000-000000170202',
      2,
      'invalidated',
      'unknown_invalidator_hash_017',
      NULL,
      'unknown_invalidator_fingerprint_017',
      now(),
      'order_completed',
      'ffffffff-ffff-ffff-ffff-ffffffffffff'
    )
  $$,
  '23503',
  NULL::text,
  'unknown invalidated_by profile is rejected'
);

-- ============================================================
-- PARENT DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000170201'
  $$,
  '23503',
  NULL::text,
  'order referenced by claim tokens cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000170003'
  $$,
  '23503',
  NULL::text,
  'profile referenced by claim tokens cannot be deleted'
);

SELECT * FROM finish();

ROLLBACK;
