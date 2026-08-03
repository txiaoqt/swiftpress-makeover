BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.release_records') IS NOT NULL,
  'release_records table exists'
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
  to_regclass('public.profiles') IS NOT NULL,
  'profiles dependency exists'
);

SELECT ok(
  to_regtype('public.release_action_type') IS NOT NULL,
  'release_action_type enum exists'
);

SELECT ok(
  to_regtype('public.verification_method') IS NOT NULL,
  'verification_method enum exists'
);

SELECT ok(
  to_regtype('public.order_type') IS NOT NULL,
  'order_type enum exists'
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
      AND type_record.typname = 'release_action_type'
  ),
  ARRAY[
    'order_released',
    'token_regenerated'
  ]::text[],
  'release_action_type contains exactly the approved labels'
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
      AND type_record.typname = 'verification_method'
  ),
  ARRAY[
    'qr_scan',
    'pin_entry'
  ]::text[],
  'verification_method contains exactly the approved labels'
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
      AND type_record.typname = 'order_type'
  ),
  ARRAY[
    'registered',
    'walk_in'
  ]::text[],
  'order_type contains exactly the approved labels'
);

-- ============================================================
-- EXACT 12-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_release_record_columns (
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

INSERT INTO expected_release_record_columns (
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
    'branch_id',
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
    4,
    'action_type',
    'public',
    'release_action_type',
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
    'verification_method',
    'public',
    'verification_method',
    'YES',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    6,
    'performed_by',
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
    7,
    'order_reference_snapshot',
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
    8,
    'customer_display_name_snapshot',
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
    9,
    'order_type_snapshot',
    'public',
    'order_type',
    'NO',
    false,
    'NO',
    NULL,
    'NEVER',
    NULL,
    NULL
  ),
  (
    10,
    'token_fingerprint',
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
    11,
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
    12,
    'occurred_at',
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
      AND table_name = 'release_records'
  ),
  12::bigint,
  'release_records has exactly 12 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'release_records'
  ),
  ARRAY[
    'id',
    'order_id',
    'branch_id',
    'action_type',
    'verification_method',
    'performed_by',
    'order_reference_snapshot',
    'customer_display_name_snapshot',
    'order_type_snapshot',
    'token_fingerprint',
    'metadata',
    'occurred_at'
  ]::text[],
  'release_records has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_release_record_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'release_records'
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
  12::bigint,
  'all release-record columns match the approved type, nullability, default-presence, identity, generation, and numeric contract'
);

SELECT ok(
  (
    SELECT is_identity = 'YES'
      AND identity_generation = 'ALWAYS'
      AND column_default IS NULL
      AND udt_schema = 'pg_catalog'
      AND udt_name = 'int8'
      AND numeric_precision = 64
      AND numeric_scale = 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'release_records'
      AND column_name = 'id'
  ),
  'id is a bigint GENERATED ALWAYS identity column without an ordinary default'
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
      AND table_name = 'release_records'
      AND column_name = 'metadata'
  ),
  'metadata defaults exactly to an empty jsonb object'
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
      AND table_name = 'release_records'
      AND column_name = 'occurred_at'
  ),
  'occurred_at defaults exactly to now()'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'release_records'
      AND column_name IN (
        'updated_at',
        'expires_at',
        'purge_at',
        'retention_until',
        'claim_token_id',
        'generation_number',
        'raw_token',
        'token_hash',
        'encrypted_token',
        'pin'
      )
  ),
  'release_records has no unapproved update, expiry, retention, claim-token, or credential column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEYS, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'release_records_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.release_records'::regclass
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
        'public.release_records'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'release_records has exactly one primary key'
);

CREATE TEMP VIEW release_records_fk_catalog AS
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
    'public.release_records'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM release_records_fk_catalog
    WHERE conname =
        'release_records_order_fkey'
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
    FROM release_records_fk_catalog
    WHERE conname =
        'release_records_branch_fkey'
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

SELECT ok(
  EXISTS (
    SELECT 1
    FROM release_records_fk_catalog
    WHERE conname =
        'release_records_performed_by_fkey'
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['performed_by']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'performed_by foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.release_records'::regclass
      AND contype = 'f'
  ),
  3::bigint,
  'release_records has exactly three foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.release_records'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'release_records has no unapproved separate UNIQUE constraint'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.release_records'::regclass
      AND contype = 'c'
      AND conname =
        'release_records_action_verification_check'
  ),
  'action and verification-method CHECK exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.release_records'::regclass
      AND contype = 'c'
  ),
  1::bigint,
  'release_records has exactly one approved CHECK constraint'
);

SELECT is(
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
        'public.release_records'::regclass
      AND constraint_record.conname =
        'release_records_action_verification_check'
      AND constraint_record.contype = 'c'
  ),
  ARRAY[
    'action_type',
    'verification_method'
  ]::text[],
  'action and verification CHECK references exactly the approved columns'
);

-- ============================================================
-- REQUIRED INDEX CONTRACTS
--
-- Later approved indexes remain allowed. These assertions verify
-- only the exact definitions of the two required named indexes.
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
        'public.release_records'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'release_records_branch_occurred_idx'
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
      ) = 'branch_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'occurred_at'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND (
        index_record.indoption[1] & 1
      ) = 1
      AND index_record.indpred IS NULL
  ),
  'branch and occurred index is exact, descending on occurred_at, valid, ready, live, nonpartial, and has no included columns'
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
        'public.release_records'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'release_records_order_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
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
      AND index_record.indpred IS NULL
  ),
  'order index is exact, ascending, valid, ready, live, nonpartial, and has no included columns'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Later migrations may add append-only, direct-write, RLS-
-- supporting, or lifecycle user triggers.
--
-- User-defined triggers are disabled only within this rolled-
-- back transaction. PostgreSQL internal FK triggers remain
-- enabled.
--
-- The test never updates or deletes a release_records row.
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

ALTER TABLE public.release_records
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
VALUES
  (
    '00000000-0000-0000-0000-000000180001',
    'Release Record Regression Branch 018',
    'Release Record Regression Address 018',
    true
  ),
  (
    '00000000-0000-0000-0000-000000180009',
    'Release Record FK Isolation Branch 018',
    'Release Record FK Isolation Address 018',
    false
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000180001'
        AND name =
          'Release Record Regression Branch 018'
        AND address =
          'Release Record Regression Address 018'
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180009'
        AND name =
          'Release Record FK Isolation Branch 018'
        AND address =
          'Release Record FK Isolation Address 018'
        AND is_active = false
      )
  ),
  2::bigint,
  'main and isolated branch prerequisites match their exact contracts'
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
    '00000000-0000-0000-0000-000000180002',
    'authenticated',
    'authenticated',
    'swiftpress-release-customer-018@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000180004',
    'authenticated',
    'authenticated',
    'swiftpress-release-admin-018@example.invalid',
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
          '00000000-0000-0000-0000-000000180002'
        AND email =
          'swiftpress-release-customer-018@example.invalid'
        AND aud = 'authenticated'
        AND role = 'authenticated'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180004'
        AND email =
          'swiftpress-release-admin-018@example.invalid'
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
    '00000000-0000-0000-0000-000000180002',
    'Release Record Customer 018',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000180004',
    'Release Record Branch Admin 018',
    'branch_admin',
    '00000000-0000-0000-0000-000000180001',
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
          '00000000-0000-0000-0000-000000180002'
        AND full_name =
          'Release Record Customer 018'
        AND role = 'customer'
        AND branch_id IS NULL
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180004'
        AND full_name =
          'Release Record Branch Admin 018'
        AND role = 'branch_admin'
        AND branch_id =
          '00000000-0000-0000-0000-000000180001'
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
  terminated_at,
  termination_reason,
  sanitized_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000180010',
  '00000000-0000-0000-0000-000000180001',
  'structural_guest_access_hash_018',
  'terminated',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:15:00+00',
  '2026-01-04 00:15:00+00',
  '2026-01-03 04:05:00+00',
  'order_completed',
  '2026-01-03 04:10:00+00',
  '2026-01-01 00:00:00+00',
  '2026-01-01 00:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.guest_sessions
    WHERE id =
        '00000000-0000-0000-0000-000000180010'
      AND branch_id =
        '00000000-0000-0000-0000-000000180001'
      AND access_token_hash =
        'structural_guest_access_hash_018'
      AND status = 'terminated'
      AND anchored_at =
        '2026-01-01 00:15:00+00'::timestamptz
      AND fallback_expires_at =
        '2026-01-04 00:15:00+00'::timestamptz
      AND terminated_at =
        '2026-01-03 04:05:00+00'::timestamptz
      AND termination_reason = 'order_completed'
      AND sanitized_at =
        '2026-01-03 04:10:00+00'::timestamptz
  ),
  1::bigint,
  'terminated walk-in guest-session prerequisite matches its exact contract'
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
    '00000000-0000-0000-0000-000000180101',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180002',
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
    '{"source":"release_records_test_018","order":"registered_release"}'::jsonb,
    '2026-01-02 00:00:00+00',
    '2026-01-02 00:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180102',
    '00000000-0000-0000-0000-000000180001',
    NULL,
    '00000000-0000-0000-0000-000000180010',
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
    '{"source":"release_records_test_018","order":"walk_in_release"}'::jsonb,
    '2026-01-03 00:00:00+00',
    '2026-01-03 00:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180103',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180002',
    NULL,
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
    '{"source":"release_records_test_018","order":"registered_regeneration"}'::jsonb,
    '2026-01-04 00:00:00+00',
    '2026-01-04 00:00:00+00'
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000180101'
        AND customer_id =
          '00000000-0000-0000-0000-000000180002'
        AND guest_session_id IS NULL
        AND order_type = 'registered'
        AND status = 'converted'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180102'
        AND customer_id IS NULL
        AND guest_session_id =
          '00000000-0000-0000-0000-000000180010'
        AND order_type = 'walk_in'
        AND status = 'converted'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180103'
        AND customer_id =
          '00000000-0000-0000-0000-000000180002'
        AND guest_session_id IS NULL
        AND order_type = 'registered'
        AND status = 'converted'
      )
  ),
  3::bigint,
  'registered, walk-in, and regeneration submission prerequisites match the exact ownership contract'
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
    '00000000-0000-0000-0000-000000180201',
    'RELEASE-RECORD-ORDER-018-001',
    '00000000-0000-0000-0000-000000180101',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180002',
    NULL,
    'bw_print',
    'registered',
    'completed',
    'standard',
    1,
    'a4',
    1,
    10.00,
    'Release Record Customer 018',
    'B&W Print',
    '{"source":"release_records_test_018","order":"registered_release"}'::jsonb,
    '2026-01-02 01:00:00+00',
    '2026-01-02 02:00:00+00',
    '2026-01-02 03:00:00+00',
    '2026-01-02 04:00:00+00',
    '2026-01-02 00:00:00+00',
    '2026-01-02 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180202',
    'RELEASE-RECORD-ORDER-018-002',
    '00000000-0000-0000-0000-000000180102',
    '00000000-0000-0000-0000-000000180001',
    NULL,
    '00000000-0000-0000-0000-000000180010',
    'bw_print',
    'walk_in',
    'completed',
    'standard',
    1,
    'a4',
    1,
    20.00,
    'Walk-in Customer 018',
    'B&W Print',
    '{"source":"release_records_test_018","order":"walk_in_release"}'::jsonb,
    '2026-01-03 01:00:00+00',
    '2026-01-03 02:00:00+00',
    '2026-01-03 03:00:00+00',
    '2026-01-03 04:00:00+00',
    '2026-01-03 00:00:00+00',
    '2026-01-03 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180203',
    'RELEASE-RECORD-ORDER-018-003',
    '00000000-0000-0000-0000-000000180103',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180002',
    NULL,
    'bw_print',
    'registered',
    'ready_for_claiming',
    'standard',
    1,
    'a4',
    1,
    30.00,
    'Release Record Customer 018',
    'B&W Print',
    '{"source":"release_records_test_018","order":"registered_regeneration"}'::jsonb,
    '2026-01-04 01:00:00+00',
    '2026-01-04 02:00:00+00',
    '2026-01-04 03:00:00+00',
    NULL,
    '2026-01-04 00:00:00+00',
    '2026-01-04 03:00:00+00'
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000180201'
        AND order_reference =
          'RELEASE-RECORD-ORDER-018-001'
        AND branch_id =
          '00000000-0000-0000-0000-000000180001'
        AND customer_id =
          '00000000-0000-0000-0000-000000180002'
        AND guest_session_id IS NULL
        AND service_code = 'bw_print'
        AND order_type = 'registered'
        AND status = 'completed'
        AND queue_lane = 'standard'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180202'
        AND order_reference =
          'RELEASE-RECORD-ORDER-018-002'
        AND branch_id =
          '00000000-0000-0000-0000-000000180001'
        AND customer_id IS NULL
        AND guest_session_id =
          '00000000-0000-0000-0000-000000180010'
        AND service_code = 'bw_print'
        AND order_type = 'walk_in'
        AND status = 'completed'
        AND queue_lane = 'standard'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000180203'
        AND order_reference =
          'RELEASE-RECORD-ORDER-018-003'
        AND branch_id =
          '00000000-0000-0000-0000-000000180001'
        AND customer_id =
          '00000000-0000-0000-0000-000000180002'
        AND guest_session_id IS NULL
        AND service_code = 'bw_print'
        AND order_type = 'registered'
        AND status = 'ready_for_claiming'
        AND queue_lane = 'standard'
      )
  ),
  3::bigint,
  'release and regeneration order prerequisites match the exact ownership, branch, service, lane, reference, type, and status contract'
);

-- Token fingerprints below are structural placeholders only.
-- They are not raw QR/PIN credentials and imply no algorithm.

INSERT INTO public.release_records (
  order_id,
  branch_id,
  action_type,
  verification_method,
  performed_by,
  order_reference_snapshot,
  customer_display_name_snapshot,
  order_type_snapshot,
  token_fingerprint,
  metadata,
  occurred_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000180201',
    '00000000-0000-0000-0000-000000180001',
    'order_released',
    'qr_scan',
    '00000000-0000-0000-0000-000000180004',
    'RELEASE-RECORD-ORDER-018-001',
    'Release Record Customer 018',
    'registered',
    'structural_fingerprint_registered_qr_018',
    '{"source":"release_records_test_018","method":"qr_scan"}'::jsonb,
    '2026-01-02 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180202',
    '00000000-0000-0000-0000-000000180001',
    'order_released',
    'pin_entry',
    '00000000-0000-0000-0000-000000180004',
    'RELEASE-RECORD-ORDER-018-002',
    'Walk-in Customer 018',
    'walk_in',
    'structural_fingerprint_walk_in_pin_018',
    '{"source":"release_records_test_018","method":"pin_entry"}'::jsonb,
    '2026-01-03 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180203',
    '00000000-0000-0000-0000-000000180001',
    'token_regenerated',
    NULL,
    '00000000-0000-0000-0000-000000180004',
    'RELEASE-RECORD-ORDER-018-003',
    'Release Record Customer 018',
    'registered',
    'structural_fingerprint_regeneration_one_018',
    '{"source":"release_records_test_018","generation":1}'::jsonb,
    '2026-01-04 03:05:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000180203',
    '00000000-0000-0000-0000-000000180001',
    'token_regenerated',
    NULL,
    '00000000-0000-0000-0000-000000180004',
    'RELEASE-RECORD-ORDER-018-003',
    'Release Record Customer 018',
    'registered',
    'structural_fingerprint_regeneration_two_018',
    '{"source":"release_records_test_018","generation":2}'::jsonb,
    '2026-01-04 03:10:00+00'
  );

INSERT INTO public.release_records (
  order_id,
  branch_id,
  action_type,
  verification_method,
  performed_by,
  order_reference_snapshot,
  customer_display_name_snapshot,
  order_type_snapshot,
  token_fingerprint
)
VALUES (
  '00000000-0000-0000-0000-000000180203',
  '00000000-0000-0000-0000-000000180001',
  'token_regenerated',
  NULL,
  '00000000-0000-0000-0000-000000180004',
  'RELEASE-RECORD-ORDER-018-003',
  'Release Record Customer 018',
  'registered',
  'structural_fingerprint_defaulted_018'
);

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000180201',
      '00000000-0000-0000-0000-000000180202',
      '00000000-0000-0000-0000-000000180203'
    )
  ),
  5::bigint,
  'valid release and regeneration audit rows are stored'
);

SELECT ok(
  (
    SELECT count(*) = 5
      AND count(DISTINCT id) = 5
      AND min(id) > 0
    FROM public.release_records
    WHERE order_id IN (
      '00000000-0000-0000-0000-000000180201',
      '00000000-0000-0000-0000-000000180202',
      '00000000-0000-0000-0000-000000180203'
    )
  ),
  'generated identity values are positive and distinct'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000180201'
      AND action_type = 'order_released'
      AND verification_method = 'qr_scan'
  ),
  1::bigint,
  'order_released accepts QR-scan verification'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000180202'
      AND action_type = 'order_released'
      AND verification_method = 'pin_entry'
  ),
  1::bigint,
  'order_released accepts PIN-entry verification'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000180203'
      AND action_type = 'token_regenerated'
      AND verification_method IS NULL
  ),
  3::bigint,
  'token_regenerated accepts null verification_method'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
      '00000000-0000-0000-0000-000000180203'
  ),
  3::bigint,
  'one order may retain multiple append-only regeneration audit rows'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
      AND id > 0
      AND metadata = '{}'::jsonb
      AND occurred_at IS NOT NULL
    FROM public.release_records
    WHERE token_fingerprint =
      'structural_fingerprint_defaulted_018'
  ),
  'identity, metadata, and occurred_at defaults are database generated'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000180201'
      AND order_reference_snapshot =
        'RELEASE-RECORD-ORDER-018-001'
      AND customer_display_name_snapshot =
        'Release Record Customer 018'
      AND order_type_snapshot = 'registered'
  ),
  1::bigint,
  'registered release snapshots are stored'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000180202'
      AND order_reference_snapshot =
        'RELEASE-RECORD-ORDER-018-002'
      AND customer_display_name_snapshot =
        'Walk-in Customer 018'
      AND order_type_snapshot = 'walk_in'
  ),
  1::bigint,
  'walk-in release snapshots are stored'
);

-- ============================================================
-- REQUIRED-FIELD REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-ORDER-018',
      'Null Order',
      'registered',
      'null_order_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'order_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      NULL,
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-BRANCH-018',
      'Null Branch',
      'registered',
      'null_branch_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'branch_id rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      NULL,
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-ACTION-018',
      'Null Action',
      'registered',
      'null_action_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'action_type rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      NULL,
      'NULL-ACTOR-018',
      'Null Actor',
      'registered',
      'null_actor_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'performed_by rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      NULL,
      'Null Reference',
      'registered',
      'null_reference_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'order_reference_snapshot rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-CUSTOMER-018',
      NULL,
      'registered',
      'null_customer_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'customer_display_name_snapshot rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-TYPE-018',
      'Null Type',
      NULL,
      'null_type_fingerprint_018'
    )
  $$,
  '23502',
  NULL::text,
  'order_type_snapshot rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-FINGERPRINT-018',
      'Null Fingerprint',
      'registered',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'token_fingerprint rejects null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint,
      metadata
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-METADATA-018',
      'Null Metadata',
      'registered',
      'null_metadata_fingerprint_018',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'metadata rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint,
      occurred_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'NULL-OCCURRED-018',
      'Null Occurred',
      'registered',
      'null_occurred_fingerprint_018',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'occurred_at rejects explicit null'
);

-- ============================================================
-- ACTION/VERIFICATION MATRIX REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180201',
      '00000000-0000-0000-0000-000000180001',
      'order_released',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'RELEASE-WITHOUT-METHOD-018',
      'Release Without Method',
      'registered',
      'release_without_method_fingerprint_018'
    )
  $$,
  '23514',
  NULL::text,
  'order_released requires verification_method'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      'qr_scan',
      '00000000-0000-0000-0000-000000180004',
      'REGENERATION-WITH-METHOD-018',
      'Regeneration With Method',
      'registered',
      'regeneration_with_method_fingerprint_018'
    )
  $$,
  '23514',
  NULL::text,
  'token_regenerated rejects verification_method'
);

-- ============================================================
-- FOREIGN-KEY AND IDENTITY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'UNKNOWN-ORDER-018',
      'Unknown Order',
      'registered',
      'unknown_order_fingerprint_018'
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'UNKNOWN-BRANCH-018',
      'Unknown Branch',
      'registered',
      'unknown_branch_fingerprint_018'
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'UNKNOWN-ACTOR-018',
      'Unknown Actor',
      'registered',
      'unknown_actor_fingerprint_018'
    )
  $$,
  '23503',
  NULL::text,
  'unknown performed_by profile is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.release_records (
      id,
      order_id,
      branch_id,
      action_type,
      verification_method,
      performed_by,
      order_reference_snapshot,
      customer_display_name_snapshot,
      order_type_snapshot,
      token_fingerprint
    )
    VALUES (
      999999,
      '00000000-0000-0000-0000-000000180203',
      '00000000-0000-0000-0000-000000180001',
      'token_regenerated',
      NULL,
      '00000000-0000-0000-0000-000000180004',
      'EXPLICIT-IDENTITY-018',
      'Explicit Identity',
      'registered',
      'explicit_identity_fingerprint_018'
    )
  $$,
  '428C9',
  NULL::text,
  'normal application insert cannot supply a non-default identity value'
);

-- ============================================================
-- ISOLATED BRANCH-FK DELETE FIXTURE
--
-- This row is created after positive workflow assertions solely
-- to isolate release_records_branch_fkey delete behavior.
--
-- It is not evidence that a protected workflow may write a
-- release record whose branch differs from the order branch.
-- Future protected workflows must reject that mismatch.
-- ============================================================

INSERT INTO public.release_records (
  order_id,
  branch_id,
  action_type,
  verification_method,
  performed_by,
  order_reference_snapshot,
  customer_display_name_snapshot,
  order_type_snapshot,
  token_fingerprint,
  metadata,
  occurred_at
)
VALUES (
  '00000000-0000-0000-0000-000000180203',
  '00000000-0000-0000-0000-000000180009',
  'token_regenerated',
  NULL,
  '00000000-0000-0000-0000-000000180004',
  'RELEASE-RECORD-ORDER-018-003',
  'Release Record Customer 018',
  'registered',
  'structural_fingerprint_branch_fk_only_018',
  '{"source":"release_records_test_018","purpose":"branch_fk_restrict_only"}'::jsonb,
  '2026-01-04 03:15:00+00'
);

-- ============================================================
-- PARENT DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000180203'
  $$,
  '23503',
  NULL::text,
  'order referenced by release records cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000180009'
  $$,
  '23503',
  NULL::text,
  'branch referenced only by release_records cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000180004'
  $$,
  '23503',
  NULL::text,
  'actor profile referenced by release records cannot be deleted'
);

SELECT * FROM finish();

-- Rows and transactional user-trigger changes roll back.
-- Identity sequence values consumed by this test may remain
-- advanced because PostgreSQL sequences are nontransactional.
-- Identity gaps are valid and are not a test failure.
ROLLBACK;
