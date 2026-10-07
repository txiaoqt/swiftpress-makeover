BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.order_files') IS NOT NULL,
  'order_files table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COMPLETE 23-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_order_file_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_order_file_columns (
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
  (1,  'id',                    'pg_catalog', 'uuid',                   'NO',  true,  NULL, NULL),
  (2,  'submission_id',         'pg_catalog', 'uuid',                   'NO',  false, NULL, NULL),
  (3,  'order_id',              'pg_catalog', 'uuid',                   'YES', false, NULL, NULL),
  (4,  'file_sequence',         'pg_catalog', 'int4',                   'NO',  true,  32,   0),
  (5,  'storage_scope',         'public',     'storage_scope',          'NO',  false, NULL, NULL),
  (6,  'original_file_name',    'pg_catalog', 'text',                   'NO',  false, NULL, NULL),
  (7,  'mime_type',             'pg_catalog', 'text',                   'NO',  false, NULL, NULL),
  (8,  'extension',             'pg_catalog', 'text',                   'NO',  false, NULL, NULL),
  (9,  'size_bytes',            'pg_catalog', 'int8',                   'NO',  false, 64,   0),
  (10, 'sha256_hex',            'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (11, 'original_bucket',       'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (12, 'original_object_path',  'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (13, 'preview_bucket',        'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (14, 'preview_object_path',   'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (15, 'page_count',            'pg_catalog', 'int4',                   'YES', false, 32,   0),
  (16, 'validation_status',     'public',     'file_validation_status', 'NO',  true,  NULL, NULL),
  (17, 'validation_message',    'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (18, 'preview_generated_at',  'pg_catalog', 'timestamptz',            'YES', false, NULL, NULL),
  (19, 'retention_delete_at',   'pg_catalog', 'timestamptz',            'YES', false, NULL, NULL),
  (20, 'deleted_at',            'pg_catalog', 'timestamptz',            'YES', false, NULL, NULL),
  (21, 'deletion_reason',       'pg_catalog', 'text',                   'YES', false, NULL, NULL),
  (22, 'created_at',            'pg_catalog', 'timestamptz',            'NO',  true,  NULL, NULL),
  (23, 'updated_at',            'pg_catalog', 'timestamptz',            'NO',  true,  NULL, NULL);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_files'
  ),
  24::bigint,
  'order_files has exactly 24 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_files'
  ),
  ARRAY[
    'id',
    'submission_id',
    'order_id',
    'file_sequence',
    'storage_scope',
    'original_file_name',
    'mime_type',
    'extension',
    'size_bytes',
    'sha256_hex',
    'original_bucket',
    'original_object_path',
    'preview_bucket',
    'preview_object_path',
    'page_count',
    'validation_status',
    'validation_message',
    'preview_generated_at',
    'retention_delete_at',
    'deleted_at',
    'deletion_reason',
    'created_at',
    'updated_at',
    'canonical_sha256_hex'
  ]::text[],
  'order_files has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_order_file_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'order_files'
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
  23::bigint,
  'all order_files columns match schema, type, nullability, defaults, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_files'
      AND column_name = 'analysis_status'
  ),
  0::bigint,
  'order_files does not duplicate analysis_status'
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
      AND table_name = 'order_files'
      AND column_name = 'id'
  ),
  'order_files id default calls gen_random_uuid()'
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
      AND table_name = 'order_files'
      AND column_name = 'created_at'
  ),
  'order_files created_at defaults to now()'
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
      AND table_name = 'order_files'
      AND column_name = 'updated_at'
  ),
  'order_files updated_at defaults to now()'
);

-- ============================================================
-- EXACT PRIMARY AND UNIQUE KEY CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'order_files_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.order_files'::regclass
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
  'order_files primary key is exactly id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'order_files_submission_sequence_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.order_files'::regclass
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
        'submission_id',
        'file_sequence'
      ]::text[]
  ),
  'submission and file sequence have the exact named unique constraint'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW order_file_fk_catalog AS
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
    'public.order_files'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_file_fk_catalog
    WHERE conname = 'order_files_submission_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_files'::regclass
      AND confrelid =
        'public.order_submissions'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['submission_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'order_files_submission_fkey has the exact RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM order_file_fk_catalog
    WHERE conname = 'order_files_order_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_files'::regclass
      AND confrelid =
        'public.orders'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['order_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'order_files_order_fkey has the exact RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM order_file_fk_catalog
  ),
  2::bigint,
  'order_files has exactly two foreign keys'
);

-- ============================================================
-- CHECK-CONSTRAINT EXISTENCE
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_file_sequence_check'
      AND contype = 'c'
  ),
  'file-sequence constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_size_bytes_check'
      AND contype = 'c'
  ),
  'file-size constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_extension_lowercase_check'
      AND contype = 'c'
  ),
  'lowercase-extension constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_page_count_check'
      AND contype = 'c'
  ),
  'page-count constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_sha256_hex_check'
      AND contype = 'c'
  ),
  'SHA-256 constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_original_storage_pair_check'
      AND contype = 'c'
  ),
  'original Storage pair constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_preview_storage_pair_check'
      AND contype = 'c'
  ),
  'preview Storage pair constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_active_original_storage_check'
      AND contype = 'c'
  ),
  'active-file original Storage constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.order_files'::regclass
      AND conname =
        'order_files_deletion_reason_check'
      AND contype = 'c'
  ),
  'deleted-file reason constraint exists'
);

-- ============================================================
-- EXACT INDEX CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_submission_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'submission_id'
  ),
  'submission lookup index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_order_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'order_id'
  ),
  'order lookup index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_original_object_uidx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'original_bucket'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'original_object_path'
      AND index_record.indpred IS NOT NULL
      AND position(
        'original_object_path IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'original object partial unique index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_preview_object_uidx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'preview_bucket'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'preview_object_path'
      AND index_record.indpred IS NOT NULL
      AND position(
        'preview_object_path IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'preview object partial unique index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_cleanup_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = false
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'retention_delete_at'
      AND index_record.indpred IS NOT NULL
      AND position(
        'deleted_at IS NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'retention_delete_at IS NOT NULL'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
  ),
  'cleanup partial index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'order_files_validation_idx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.order_files'::regclass
      AND index_record.indisunique = false
      AND index_record.indpred IS NULL
      AND index_record.indnkeyatts = 1
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'validation_status'
  ),
  'validation index uses validation_status only'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER CONTRACT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
        'set_order_files_updated_at'
      AND trigger_record.tgrelid =
        'public.order_files'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgtype = 19
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
  ),
  'order_files trigger is exactly BEFORE UPDATE FOR EACH ROW using public.set_updated_at()'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid =
        'public.order_files'::regclass
      AND tgname =
        'set_order_files_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one order_files updated_at trigger exists'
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
VALUES (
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
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE code = 'bw_print'
      AND display_name = 'B&W Print'
      AND allows_registered_orders = true
      AND allows_walk_in_orders = true
      AND requires_afa = true
      AND maximum_files = 10
      AND queue_lane = 'standard'
      AND estimate_mode = 'queue_based'
  ),
  1::bigint,
  'B&W service prerequisite matches its contract'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000060001',
  'Order Files Regression Branch 006',
  'Order Files Regression Address 006',
  true
)
ON CONFLICT DO NOTHING;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000060001';

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000060001'
      AND name =
        'Order Files Regression Branch 006'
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
  '00000000-0000-0000-0000-000000060002',
  'authenticated',
  'authenticated',
  'swiftpress-order-files-test-006@example.invalid',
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
  '00000000-0000-0000-0000-000000060002',
  'Order Files Regression Customer 006',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000060002'
      AND full_name =
        'Order Files Regression Customer 006'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'test customer matches its contract'
);

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash
)
VALUES (
  '00000000-0000-0000-0000-000000060003',
  '00000000-0000-0000-0000-000000060001',
  'test_order_files_guest_token_hash_006'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.guest_sessions
    WHERE id =
      '00000000-0000-0000-0000-000000060003'
      AND branch_id =
        '00000000-0000-0000-0000-000000060001'
      AND status = 'open'
  ),
  1::bigint,
  'test guest session matches its contract'
);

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
VALUES
(
  '00000000-0000-0000-0000-000000060101',
  '00000000-0000-0000-0000-000000060001',
  '00000000-0000-0000-0000-000000060002',
  NULL,
  'bw_print',
  'registered',
  1,
  1,
  10.00,
  0.00,
  0.00,
  10.00,
  '{"source":"test_006"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000060102',
  '00000000-0000-0000-0000-000000060001',
  NULL,
  '00000000-0000-0000-0000-000000060003',
  'bw_print',
  'walk_in',
  1,
  1,
  10.00,
  0.00,
  0.00,
  10.00,
  '{"source":"test_006"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000060103',
  '00000000-0000-0000-0000-000000060001',
  '00000000-0000-0000-0000-000000060002',
  NULL,
  'bw_print',
  'registered',
  1,
  1,
  10.00,
  0.00,
  0.00,
  10.00,
  '{"source":"test_006"}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000060101',
      '00000000-0000-0000-0000-000000060102',
      '00000000-0000-0000-0000-000000060103'
    )
      AND branch_id =
        '00000000-0000-0000-0000-000000060001'
      AND service_code = 'bw_print'
  ),
  3::bigint,
  'test submissions match their contracts'
);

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
  total_pages,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  pricing_snapshot,
  confirmed_at
)
VALUES (
  '00000000-0000-0000-0000-000000060201',
  'ORD-006-PARENT',
  '00000000-0000-0000-0000-000000060101',
  '00000000-0000-0000-0000-000000060001',
  '00000000-0000-0000-0000-000000060002',
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  1,
  1,
  10.00,
  'Order Files Regression Customer 006',
  'B&W Print',
  '{"source":"test_006","total":10.00}'::jsonb,
  now()
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000060201'
      AND order_reference = 'ORD-006-PARENT'
      AND submission_id =
        '00000000-0000-0000-0000-000000060101'
  ),
  1::bigint,
  'test parent order matches its contract'
);

-- ============================================================
-- SEMANTIC DEFAULTS
-- ============================================================

INSERT INTO public.order_files (
  submission_id,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path
)
VALUES (
  '00000000-0000-0000-0000-000000060103',
  'registered',
  'default-document.pdf',
  'application/pdf',
  'pdf',
  1024,
  'private-order-files',
  'test/006/default-document.pdf'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 1
  ),
  1::bigint,
  'exactly one default-behavior fixture exists'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 1
  ),
  'id default generates a UUID'
);

SELECT is(
  (
    SELECT validation_status
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 1
  ),
  'pending'::public.file_validation_status,
  'validation_status defaults to pending'
);

SELECT ok(
  (
    SELECT created_at = now()
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 1
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT updated_at = now()
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 1
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- VALID FILE RECORDS
-- ============================================================

INSERT INTO public.order_files (
  submission_id,
  order_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  sha256_hex,
  original_bucket,
  original_object_path,
  preview_bucket,
  preview_object_path,
  page_count,
  validation_status,
  preview_generated_at
)
VALUES (
  '00000000-0000-0000-0000-000000060101',
  '00000000-0000-0000-0000-000000060201',
  1,
  'registered',
  'order-linked-document.pdf',
  'application/pdf',
  'pdf',
  2048,
  repeat('a', 64),
  'private-order-files',
  'test/006/order-linked-document.pdf',
  'private-order-previews',
  'test/006/order-linked-document-preview.pdf',
  1,
  'valid',
  now()
);

INSERT INTO public.order_files (
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path
)
VALUES (
  '00000000-0000-0000-0000-000000060102',
  1,
  'walk_in_temporary',
  'walk-in-document.pdf',
  'application/pdf',
  'pdf',
  1024,
  'private-order-files',
  'test/006/walk-in-document.pdf'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060101'
      AND order_id =
        '00000000-0000-0000-0000-000000060201'
      AND storage_scope = 'registered'
      AND validation_status = 'valid'
      AND sha256_hex = repeat('a', 64)
      AND page_count = 1
  ),
  1::bigint,
  'valid registered order-linked file is accepted'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060102'
      AND order_id IS NULL
      AND storage_scope = 'walk_in_temporary'
      AND validation_status = 'pending'
  ),
  1::bigint,
  'valid walk-in temporary file is accepted'
);

-- ============================================================
-- TEST-ONLY INSERT HELPER
-- ============================================================

CREATE OR REPLACE FUNCTION pg_temp.insert_test_order_file(
  p_submission_id uuid,
  p_file_sequence integer,
  p_original_object_path text,
  p_order_id uuid DEFAULT NULL,
  p_storage_scope public.storage_scope
    DEFAULT 'registered'::public.storage_scope,
  p_original_file_name text DEFAULT 'test-document.pdf',
  p_mime_type text DEFAULT 'application/pdf',
  p_extension text DEFAULT 'pdf',
  p_size_bytes bigint DEFAULT 1024,
  p_sha256_hex text DEFAULT NULL,
  p_original_bucket text DEFAULT 'private-order-files',
  p_preview_bucket text DEFAULT NULL,
  p_preview_object_path text DEFAULT NULL,
  p_page_count integer DEFAULT NULL,
  p_validation_status public.file_validation_status
    DEFAULT 'pending'::public.file_validation_status,
  p_validation_message text DEFAULT NULL,
  p_preview_generated_at timestamptz DEFAULT NULL,
  p_retention_delete_at timestamptz DEFAULT NULL,
  p_deleted_at timestamptz DEFAULT NULL,
  p_deletion_reason text DEFAULT NULL,
  p_created_at timestamptz
    DEFAULT '2026-01-01 00:00:00+00',
  p_updated_at timestamptz
    DEFAULT '2026-01-01 00:00:00+00'
)
RETURNS void
LANGUAGE sql
SET search_path = pg_temp, public, pg_catalog
AS $function$
  INSERT INTO public.order_files (
    submission_id,
    order_id,
    file_sequence,
    storage_scope,
    original_file_name,
    mime_type,
    extension,
    size_bytes,
    sha256_hex,
    original_bucket,
    original_object_path,
    preview_bucket,
    preview_object_path,
    page_count,
    validation_status,
    validation_message,
    preview_generated_at,
    retention_delete_at,
    deleted_at,
    deletion_reason,
    created_at,
    updated_at
  )
  VALUES (
    p_submission_id,
    p_order_id,
    p_file_sequence,
    p_storage_scope,
    p_original_file_name,
    p_mime_type,
    p_extension,
    p_size_bytes,
    p_sha256_hex,
    p_original_bucket,
    p_original_object_path,
    p_preview_bucket,
    p_preview_object_path,
    p_page_count,
    p_validation_status,
    p_validation_message,
    p_preview_generated_at,
    p_retention_delete_at,
    p_deleted_at,
    p_deletion_reason,
    p_created_at,
    p_updated_at
  );
$function$;

-- ============================================================
-- VALUE AND FORMAT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      0,
      'test/006/sequence-zero.pdf'
    )
  $$,
  '23514',
  NULL::text,
  'file_sequence rejects zero'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      -1,
      'test/006/sequence-negative.pdf'
    )
  $$,
  '23514',
  NULL::text,
  'file_sequence rejects negative values'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/size-zero.pdf',
      p_size_bytes => 0
    )
  $$,
  '23514',
  NULL::text,
  'size_bytes rejects zero'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/size-negative.pdf',
      p_size_bytes => -1
    )
  $$,
  '23514',
  NULL::text,
  'size_bytes rejects negative values'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/uppercase-extension.PDF',
      p_extension => 'PDF'
    )
  $$,
  '23514',
  NULL::text,
  'extension rejects uppercase values'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/page-zero.pdf',
      p_page_count => 0
    )
  $$,
  '23514',
  NULL::text,
  'page_count rejects zero'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/page-negative.pdf',
      p_page_count => -1
    )
  $$,
  '23514',
  NULL::text,
  'page_count rejects negative values'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/hash-short.pdf',
      p_sha256_hex => repeat('a', 63)
    )
  $$,
  '23514',
  NULL::text,
  'SHA-256 rejects values shorter than 64 characters'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/hash-uppercase.pdf',
      p_sha256_hex => repeat('A', 64)
    )
  $$,
  '23514',
  NULL::text,
  'SHA-256 rejects uppercase hexadecimal values'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/hash-invalid-character.pdf',
      p_sha256_hex =>
        repeat('a', 63) || 'g'
    )
  $$,
  '23514',
  NULL::text,
  'SHA-256 rejects nonhexadecimal characters'
);

-- ============================================================
-- STORAGE-PAIR AND DELETION REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      NULL
    )
  $$,
  '23514',
  NULL::text,
  'original bucket without original path is rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/original-path-only.pdf',
      p_original_bucket => NULL
    )
  $$,
  '23514',
  NULL::text,
  'original path without original bucket is rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/preview-bucket-only.pdf',
      p_preview_bucket => 'private-order-previews'
    )
  $$,
  '23514',
  NULL::text,
  'preview bucket without preview path is rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/preview-path-only.pdf',
      p_preview_object_path =>
        'test/006/preview-path-only-preview.pdf'
    )
  $$,
  '23514',
  NULL::text,
  'preview path without preview bucket is rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      NULL,
      p_original_bucket => NULL
    )
  $$,
  '23514',
  NULL::text,
  'active files require original Storage metadata'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/deleted-without-reason.pdf',
      p_deleted_at =>
        '2026-01-02 00:00:00+00',
      p_deletion_reason => NULL
    )
  $$,
  '23514',
  NULL::text,
  'deleted files require a deletion reason'
);

-- ============================================================
-- UNIQUENESS REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      1,
      'test/006/duplicate-sequence.pdf'
    )
  $$,
  '23505',
  NULL::text,
  'submission file_sequence values are unique'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      4,
      'test/006/default-document.pdf'
    )
  $$,
  '23505',
  NULL::text,
  'original Storage objects cannot be duplicated'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      5,
      'test/006/duplicate-preview-source.pdf',
      p_preview_bucket =>
        'private-order-previews',
      p_preview_object_path =>
        'test/006/order-linked-document-preview.pdf'
    )
  $$,
  '23505',
  NULL::text,
  'preview Storage objects cannot be duplicated'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000069999',
      1,
      'test/006/missing-submission.pdf'
    )
  $$,
  '23503',
  NULL::text,
  'unknown submissions are rejected'
);

SELECT throws_ok(
  $$
    SELECT pg_temp.insert_test_order_file(
      '00000000-0000-0000-0000-000000060103',
      90,
      'test/006/missing-order.pdf',
      p_order_id =>
        '00000000-0000-0000-0000-000000069999'
    )
  $$,
  '23503',
  NULL::text,
  'unknown orders are rejected'
);

-- ============================================================
-- BEHAVIORAL DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000060102'
  $$,
  '23503',
  NULL::text,
  'a submission referenced by order_files cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000060201'
  $$,
  '23503',
  NULL::text,
  'an order referenced by order_files cannot be deleted'
);

-- ============================================================
-- SNAPSHOT-SAFE UPDATED_AT BEHAVIOR
-- ============================================================

SELECT pg_temp.insert_test_order_file(
  '00000000-0000-0000-0000-000000060103',
  3,
  'test/006/updated-at-document.pdf',
  p_created_at =>
    '2000-01-01 00:00:00+00',
  p_updated_at =>
    '2000-01-01 00:00:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 3
  ),
  1::bigint,
  'exactly one dedicated updated_at fixture exists before update'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 3
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores the explicit original timestamp'
);

UPDATE public.order_files
SET updated_at =
  '1999-01-01 00:00:00+00'
WHERE submission_id =
    '00000000-0000-0000-0000-000000060103'
  AND file_sequence = 3;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 3
  ),
  1::bigint,
  'exactly one dedicated updated_at fixture exists after update'
);

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 3
  ),
  'database trigger overrides a stale updated_at value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000060103'
      AND file_sequence = 3
  ),
  'order_files updated_at advances beyond its original value'
);

SELECT * FROM finish();

ROLLBACK;
