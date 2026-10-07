BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND ENUM EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.payments') IS NOT NULL,
  'payments table exists'
);

SELECT ok(
  to_regclass('public.order_submissions') IS NOT NULL,
  'order_submissions dependency exists'
);

SELECT ok(
  to_regclass('public.orders') IS NOT NULL,
  'orders dependency exists'
);

SELECT ok(
  to_regtype('public.payment_method') IS NOT NULL,
  'payment_method enum exists'
);

SELECT ok(
  to_regtype('public.payment_status') IS NOT NULL,
  'payment_status enum exists'
);

-- ============================================================
-- FROZEN ENUM CONTRACTS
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
      AND type_record.typname = 'payment_method'
  ),
  ARRAY[
    'cash',
    'gcash_counter',
    'gcash_online'
  ]::text[],
  'payment_method contains exactly the approved labels'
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
      AND type_record.typname = 'payment_status'
  ),
  ARRAY[
    'pending',
    'successful',
    'failed',
    'expired'
  ]::text[],
  'payment_status contains exactly the approved labels'
);

-- ============================================================
-- EXACT 16-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_payment_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_payment_columns (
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
  (1,  'id',                 'pg_catalog', 'uuid',           'NO',  true,  NULL, NULL),
  (2,  'submission_id',      'pg_catalog', 'uuid',           'NO',  false, NULL, NULL),
  (3,  'order_id',           'pg_catalog', 'uuid',           'YES', false, NULL, NULL),
  (4,  'branch_id',          'pg_catalog', 'uuid',           'NO',  false, NULL, NULL),
  (5,  'method',             'public',     'payment_method', 'NO',  false, NULL, NULL),
  (6,  'status',             'public',     'payment_status', 'NO',  true,  NULL, NULL),
  (7,  'amount',             'pg_catalog', 'numeric',        'NO',  false, 12,   2),
  (8,  'provider',           'pg_catalog', 'text',           'YES', false, NULL, NULL),
  (9,  'provider_reference', 'pg_catalog', 'text',           'YES', false, NULL, NULL),
  (10, 'idempotency_key',    'pg_catalog', 'text',           'NO',  false, NULL, NULL),
  (11, 'paid_at',            'pg_catalog', 'timestamptz',    'YES', false, NULL, NULL),
  (12, 'failed_at',          'pg_catalog', 'timestamptz',    'YES', false, NULL, NULL),
  (13, 'expires_at',         'pg_catalog', 'timestamptz',    'YES', false, NULL, NULL),
  (14, 'metadata',           'pg_catalog', 'jsonb',          'NO',  true,  NULL, NULL),
  (15, 'created_at',         'pg_catalog', 'timestamptz',    'NO',  true,  NULL, NULL),
  (16, 'updated_at',         'pg_catalog', 'timestamptz',    'NO',  true,  NULL, NULL);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
  ),
  16::bigint,
  'payments has exactly 16 columns'
);

SELECT is(
  (
    SELECT array_agg(column_name ORDER BY ordinal_position)::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
  ),
  ARRAY[
    'id',
    'submission_id',
    'order_id',
    'branch_id',
    'method',
    'status',
    'amount',
    'provider',
    'provider_reference',
    'idempotency_key',
    'paid_at',
    'failed_at',
    'expires_at',
    'metadata',
    'created_at',
    'updated_at'
  ]::text[],
  'payments has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_payment_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'payments'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (actual.column_default IS NOT NULL) = expected.has_default
      AND actual.numeric_precision IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale IS NOT DISTINCT FROM expected.numeric_scale
  ),
  16::bigint,
  'all payment columns match type, nullability, defaults, precision, and scale'
);

-- ============================================================
-- DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT position('gen_random_uuid()' IN lower(column_default)) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
      AND column_name = 'id'
  ),
  'id defaults to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT position('''pending''' IN lower(column_default)) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
      AND column_name = 'status'
  ),
  'status defaults to pending'
);

SELECT ok(
  (
    SELECT position('''{}''' IN column_default) > 0
      AND position('jsonb' IN lower(column_default)) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
      AND column_name = 'metadata'
  ),
  'metadata defaults to an empty JSON object'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(replace(column_default, 'pg_catalog.', ''))
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT position(
      'now()'
      IN lower(replace(column_default, 'pg_catalog.', ''))
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'payments'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- REQUIRED PRIMARY KEY AND UNIQUE CONSTRAINT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'payments_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid = 'public.payments'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(constraint_record.conkey)
          WITH ORDINALITY AS key_record(attnum, key_order)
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
    WHERE constraint_record.conname = 'payments_idempotency_key_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid = 'public.payments'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(constraint_record.conkey)
          WITH ORDINALITY AS key_record(attnum, key_order)
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid = constraint_record.conrelid
          AND attribute_record.attnum = key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['idempotency_key']::text[]
  ),
  'idempotency_key has the required UNIQUE constraint'
);

-- ============================================================
-- REQUIRED FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW payment_fk_catalog AS
SELECT
  constraint_record.conname,
  constraint_record.confrelid,
  constraint_record.confdeltype,
  ARRAY(
    SELECT child_attribute.attname::text
    FROM unnest(constraint_record.conkey)
      WITH ORDINALITY AS child_key(attnum, key_order)
    JOIN pg_attribute AS child_attribute
      ON child_attribute.attrelid = constraint_record.conrelid
      AND child_attribute.attnum = child_key.attnum
    ORDER BY child_key.key_order
  ) AS child_columns,
  ARRAY(
    SELECT parent_attribute.attname::text
    FROM unnest(constraint_record.confkey)
      WITH ORDINALITY AS parent_key(attnum, key_order)
    JOIN pg_attribute AS parent_attribute
      ON parent_attribute.attrelid = constraint_record.confrelid
      AND parent_attribute.attnum = parent_key.attnum
    ORDER BY parent_key.key_order
  ) AS parent_columns
FROM pg_constraint AS constraint_record
WHERE constraint_record.conrelid = 'public.payments'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM payment_fk_catalog
    WHERE conname = 'payments_submission_fkey'
      AND confrelid = 'public.order_submissions'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['submission_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'submission foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM payment_fk_catalog
    WHERE conname = 'payments_order_fkey'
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
    FROM payment_fk_catalog
    WHERE conname = 'payments_branch_fkey'
      AND confrelid = 'public.branches'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['branch_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'branch foreign key is exact and uses ON DELETE RESTRICT'
);

-- ============================================================
-- REQUIRED CHECK CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_amount_check'
      AND position('amount >' IN lower(pg_get_constraintdef(oid))) > 0
  ),
  'amount CHECK requires a positive value'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_successful_paid_at_check'
      AND position('successful' IN lower(pg_get_constraintdef(oid))) > 0
      AND position('paid_at is not null' IN lower(pg_get_constraintdef(oid))) > 0
  ),
  'successful status requires paid_at'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_failed_failed_at_check'
      AND position('failed' IN lower(pg_get_constraintdef(oid))) > 0
      AND position('failed_at is not null' IN lower(pg_get_constraintdef(oid))) > 0
  ),
  'failed status requires failed_at'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_expired_expires_at_check'
      AND position('expired' IN lower(pg_get_constraintdef(oid))) > 0
      AND position('expires_at is not null' IN lower(pg_get_constraintdef(oid))) > 0
  ),
  'expired status requires expires_at'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_pending_timestamp_check'
      AND position('paid_at is null' IN lower(pg_get_constraintdef(oid))) > 0
      AND position('failed_at is null' IN lower(pg_get_constraintdef(oid))) > 0
  ),
  'pending status requires paid_at and failed_at to remain null'
);

-- ============================================================
-- REQUIRED INDEXES
-- Extra indexes added by later approved migrations are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_record.indrelid = 'public.payments'::regclass
      AND index_class.relname = 'one_successful_payment_per_submission_idx'
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'submission_id'
      AND position(
        'successful'
        IN lower(pg_get_expr(index_record.indpred, index_record.indrelid))
      ) > 0
  ),
  'successful-submission index is exact and partial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_record.indrelid = 'public.payments'::regclass
      AND index_class.relname = 'one_successful_payment_per_order_idx'
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'order_id'
      AND position(
        'successful'
        IN lower(pg_get_expr(index_record.indpred, index_record.indrelid))
      ) > 0
      AND position(
        'order_id is not null'
        IN lower(pg_get_expr(index_record.indpred, index_record.indrelid))
      ) > 0
  ),
  'successful-order index is exact and partial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_record.indrelid = 'public.payments'::regclass
      AND index_class.relname = 'payments_provider_reference_uidx'
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'provider'
      AND pg_get_indexdef(index_record.indexrelid, 2, true) = 'provider_reference'
      AND position(
        'provider_reference is not null'
        IN lower(pg_get_expr(index_record.indpred, index_record.indrelid))
      ) > 0
  ),
  'provider-reference index is exact, unique, and partial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_record.indrelid = 'public.payments'::regclass
      AND index_class.relname = 'payments_branch_paid_idx'
      AND index_record.indisunique = false
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'branch_id'
      AND pg_get_indexdef(index_record.indexrelid, 2, true) = 'paid_at'
      AND (index_record.indoption[1] & 1) = 1
      AND position(
        'successful'
        IN lower(pg_get_expr(index_record.indpred, index_record.indrelid))
      ) > 0
  ),
  'branch-paid index is exact, descending, and partial'
);

-- ============================================================
-- REQUIRED UPDATED_AT TRIGGER
-- Extra triggers added by later approved migrations are allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.payments'::regclass
      AND NOT tgisinternal
      AND tgname = 'set_payments_updated_at'
      AND tgfoid::regprocedure::text = 'set_updated_at()'
      AND tgtype = 19
  ),
  'payments updated_at trigger is a row-level BEFORE UPDATE trigger'
);

-- ============================================================
-- CONFLICT-SAFE FIXTURES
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

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000130001',
  'Payment Regression Branch 013',
  'Payment Regression Address 013',
  true
)
ON CONFLICT (id) DO NOTHING;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000130001';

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
  '00000000-0000-0000-0000-000000130002',
  'authenticated',
  'authenticated',
  'swiftpress-payment-test-013@example.invalid',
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
  '00000000-0000-0000-0000-000000130002',
  'Payment Customer 013',
  'customer',
  true
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash
)
VALUES (
  '00000000-0000-0000-0000-000000130003',
  '00000000-0000-0000-0000-000000130001',
  'payment-test-token-hash-013'
)
ON CONFLICT (id) DO NOTHING;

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
  '00000000-0000-0000-0000-000000130101',
  '00000000-0000-0000-0000-000000130001',
  '00000000-0000-0000-0000-000000130002',
  NULL,
  'bw_print',
  'registered',
  'payment_pending',
  'a4',
  1,
  10,
  100.00,
  0.00,
  0.00,
  100.00,
  '{"source":"payment_test_013","total":100}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000130102',
  '00000000-0000-0000-0000-000000130001',
  '00000000-0000-0000-0000-000000130002',
  NULL,
  'bw_print',
  'registered',
  'payment_pending',
  'a4',
  1,
  8,
  80.00,
  0.00,
  0.00,
  80.00,
  '{"source":"payment_test_013","total":80}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000130103',
  '00000000-0000-0000-0000-000000130001',
  '00000000-0000-0000-0000-000000130002',
  NULL,
  'bw_print',
  'registered',
  'payment_pending',
  'a4',
  1,
  6,
  60.00,
  0.00,
  0.00,
  60.00,
  '{"source":"payment_test_013","total":60}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000130104',
  '00000000-0000-0000-0000-000000130001',
  '00000000-0000-0000-0000-000000130002',
  NULL,
  'bw_print',
  'registered',
  'payment_pending',
  'a4',
  1,
  4,
  40.00,
  0.00,
  0.00,
  40.00,
  '{"source":"payment_test_013","total":40}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000130105',
  '00000000-0000-0000-0000-000000130001',
  NULL,
  '00000000-0000-0000-0000-000000130003',
  'bw_print',
  'walk_in',
  'converted',
  'a4',
  1,
  5,
  50.00,
  0.00,
  0.00,
  50.00,
  '{"source":"payment_test_013","total":50}'::jsonb,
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
  pricing_snapshot
)
VALUES (
  '00000000-0000-0000-0000-000000130201',
  'PAYMENT-ORDER-013',
  '00000000-0000-0000-0000-000000130105',
  '00000000-0000-0000-0000-000000130001',
  NULL,
  '00000000-0000-0000-0000-000000130003',
  'bw_print',
  'walk_in',
  'pending',
  'standard',
  1,
  'a4',
  5,
  50.00,
  'Walk-in Customer',
  'B&W Print',
  '{"source":"payment_test_013","total":50}'::jsonb
)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- VALID PAYMENT ATTEMPTS
-- ============================================================

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  amount,
  provider,
  provider_reference,
  idempotency_key,
  expires_at,
  metadata
)
VALUES (
  '00000000-0000-0000-0000-000000130101',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  100.00,
  'gcash',
  'PENDING-013',
  'payment-pending-013',
  now() + interval '15 minutes',
  '{"attempt":1}'::jsonb
);

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  status,
  amount,
  provider,
  provider_reference,
  idempotency_key,
  paid_at,
  metadata
)
VALUES (
  '00000000-0000-0000-0000-000000130101',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  'successful',
  100.00,
  'gcash',
  'SUCCESS-013',
  'payment-success-013',
  now(),
  '{"verified":true}'::jsonb
);

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  status,
  amount,
  provider,
  provider_reference,
  idempotency_key,
  failed_at
)
VALUES (
  '00000000-0000-0000-0000-000000130102',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  'failed',
  80.00,
  'gcash',
  'FAILED-013',
  'payment-failed-013',
  now()
);

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  status,
  amount,
  provider,
  provider_reference,
  idempotency_key,
  expires_at
)
VALUES (
  '00000000-0000-0000-0000-000000130103',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  'expired',
  60.00,
  'gcash',
  'EXPIRED-013',
  'payment-expired-013',
  now()
);

INSERT INTO public.payments (
  submission_id,
  order_id,
  branch_id,
  method,
  status,
  amount,
  provider,
  provider_reference,
  idempotency_key,
  paid_at
)
VALUES (
  '00000000-0000-0000-0000-000000130105',
  '00000000-0000-0000-0000-000000130201',
  '00000000-0000-0000-0000-000000130001',
  'cash',
  'successful',
  50.00,
  'counter',
  'COUNTER-SUCCESS-013',
  'payment-counter-success-013',
  now()
);

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  amount,
  idempotency_key
)
VALUES (
  '00000000-0000-0000-0000-000000130104',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  40.00,
  'payment-defaults-013'
);

INSERT INTO public.payments (
  submission_id,
  branch_id,
  method,
  amount,
  idempotency_key,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000130104',
  '00000000-0000-0000-0000-000000130001',
  'gcash_online',
  40.00,
  'payment-updated-at-013',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

-- ============================================================
-- VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.payments
    WHERE idempotency_key IN (
      'payment-pending-013',
      'payment-success-013',
      'payment-failed-013',
      'payment-expired-013',
      'payment-counter-success-013',
      'payment-defaults-013',
      'payment-updated-at-013'
    )
  ),
  7::bigint,
  'all valid payment-attempt fixtures are stored'
);

SELECT ok(
  (
    SELECT status = 'pending'
      AND metadata = '{}'::jsonb
      AND paid_at IS NULL
      AND failed_at IS NULL
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
    FROM public.payments
    WHERE idempotency_key = 'payment-defaults-013'
  ),
  'payment defaults are database generated'
);

SELECT ok(
  (
    SELECT status = 'successful'
      AND amount = 100.00
      AND paid_at IS NOT NULL
    FROM public.payments
    WHERE idempotency_key = 'payment-success-013'
  ),
  'successful online payment preserves amount and paid timestamp'
);

SELECT ok(
  (
    SELECT method = 'cash'
      AND order_id = '00000000-0000-0000-0000-000000130201'
      AND status = 'successful'
      AND paid_at IS NOT NULL
    FROM public.payments
    WHERE idempotency_key = 'payment-counter-success-013'
  ),
  'successful counter payment may link to an existing walk-in order'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.payments
    WHERE submission_id = '00000000-0000-0000-0000-000000130101'
  ),
  2::bigint,
  'one submission may have multiple attempts but only one successful payment'
);

-- ============================================================
-- AMOUNT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      0,
      'payment-zero-amount-013'
    )
  $$,
  '23514',
  NULL::text,
  'zero payment amount is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      -0.01,
      'payment-negative-amount-013'
    )
  $$,
  '23514',
  NULL::text,
  'negative payment amount is rejected'
);

-- ============================================================
-- STATUS/TIMESTAMP REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'successful',
      40.00,
      'successful-without-paid-at-013'
    )
  $$,
  '23514',
  NULL::text,
  'successful payment without paid_at is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'failed',
      40.00,
      'failed-without-failed-at-013'
    )
  $$,
  '23514',
  NULL::text,
  'failed payment without failed_at is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'expired',
      40.00,
      'expired-without-expires-at-013'
    )
  $$,
  '23514',
  NULL::text,
  'expired payment without expires_at is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key,
      paid_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'pending',
      40.00,
      'pending-with-paid-at-013',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'pending payment with paid_at is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key,
      failed_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'pending',
      40.00,
      'pending-with-failed-at-013',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'pending payment with failed_at is rejected'
);

-- ============================================================
-- DUPLICATE-PROTECTION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      40.00,
      'payment-pending-013'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate idempotency key is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key,
      paid_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000130101',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'successful',
      100.00,
      'second-success-for-submission-013',
      now()
    )
  $$,
  '23505',
  NULL::text,
  'a submission cannot have two successful payments'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      order_id,
      branch_id,
      method,
      status,
      amount,
      idempotency_key,
      paid_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130201',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      'successful',
      40.00,
      'second-success-for-order-013',
      now()
    )
  $$,
  '23505',
  NULL::text,
  'an order cannot have two successful payments'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      provider,
      provider_reference,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      40.00,
      'gcash',
      'SUCCESS-013',
      'duplicate-provider-reference-013'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate provider and provider-reference pair is rejected'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      40.00,
      'unknown-submission-013'
    )
  $$,
  '23503',
  NULL::text,
  'unknown submission is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      order_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      '00000000-0000-0000-0000-000000130001',
      'gcash_online',
      40.00,
      'unknown-order-013'
    )
  $$,
  '23503',
  NULL::text,
  'unknown order is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.payments (
      submission_id,
      branch_id,
      method,
      amount,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000130104',
      'ffffffff-ffff-ffff-ffff-ffffffffffff',
      'gcash_online',
      40.00,
      'unknown-branch-013'
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch is rejected'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id = '00000000-0000-0000-0000-000000130102'
  $$,
  '23503',
  NULL::text,
  'submission referenced by a payment cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id = '00000000-0000-0000-0000-000000130201'
  $$,
  '23503',
  NULL::text,
  'order referenced by a payment cannot be deleted'
);

-- ============================================================
-- UPDATED_AT BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT updated_at
    FROM public.payments
    WHERE idempotency_key = 'payment-updated-at-013'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.payments
SET updated_at = '1999-01-01 00:00:00+00'
WHERE idempotency_key = 'payment-updated-at-013';

SELECT ok(
  (
    SELECT updated_at <> '1999-01-01 00:00:00+00'::timestamptz
    FROM public.payments
    WHERE idempotency_key = 'payment-updated-at-013'
  ),
  'updated_at trigger overrides a stale caller-supplied value'
);

SELECT ok(
  (
    SELECT updated_at > '2000-01-01 00:00:00+00'::timestamptz
    FROM public.payments
    WHERE idempotency_key = 'payment-updated-at-013'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;