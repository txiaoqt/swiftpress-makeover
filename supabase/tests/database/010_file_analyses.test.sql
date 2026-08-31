BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND ENUM EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.file_analyses') IS NOT NULL,
  'file_analyses table exists'
);

SELECT ok(
  to_regtype('public.analysis_status') IS NOT NULL,
  'analysis_status enum exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

SELECT is(
  (
    SELECT array_agg(
      enum_record.enumlabel
      ORDER BY enum_record.enumsortorder
    )::text[]
    FROM pg_enum AS enum_record
    JOIN pg_type AS type_record
      ON type_record.oid = enum_record.enumtypid
    JOIN pg_namespace AS namespace_record
      ON namespace_record.oid = type_record.typnamespace
    WHERE namespace_record.nspname = 'public'
      AND type_record.typname = 'analysis_status'
  ),
  ARRAY[
    'queued',
    'processing',
    'completed',
    'failed'
  ]::text[],
  'analysis_status has exactly the four approved AFA lifecycle values'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_enum AS enum_record
    JOIN pg_type AS type_record
      ON type_record.oid = enum_record.enumtypid
    JOIN pg_namespace AS namespace_record
      ON namespace_record.oid = type_record.typnamespace
    WHERE namespace_record.nspname = 'public'
      AND type_record.typname = 'analysis_status'
      AND enum_record.enumlabel = 'not_required'
  ),
  0::bigint,
  'analysis_status does not contain the withdrawn not_required value'
);

-- ============================================================
-- EXACT 16-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_file_analysis_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_file_analysis_columns (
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
  (1,  'id',             'pg_catalog', 'uuid',            'NO',  true,  NULL, NULL),
  (2,  'file_id',        'pg_catalog', 'uuid',            'NO',  false, NULL, NULL),
  (3,  'service_code',   'pg_catalog', 'text',            'NO',  false, NULL, NULL),
  (4,  'status',         'public',     'analysis_status', 'NO',  true,  NULL, NULL),
  (5,  'engine_version', 'pg_catalog', 'text',            'YES', false, NULL, NULL),
  (6,  'total_pages',    'pg_catalog', 'int4',            'YES', false, 32,   0),
  (7,  'summary',        'pg_catalog', 'jsonb',           'NO',  true,  NULL, NULL),
  (8,  'error_code',     'pg_catalog', 'text',            'YES', false, NULL, NULL),
  (9,  'error_message',  'pg_catalog', 'text',            'YES', false, NULL, NULL),
  (10, 'started_at',     'pg_catalog', 'timestamptz',     'YES', false, NULL, NULL),
  (11, 'completed_at',   'pg_catalog', 'timestamptz',     'YES', false, NULL, NULL),
  (12, 'created_at',     'pg_catalog', 'timestamptz',     'NO',  true,  NULL, NULL),
  (13, 'updated_at',      'pg_catalog', 'timestamptz', 'NO',  true,  NULL, NULL),
  (14, 'worker_id',       'pg_catalog', 'text',        'YES', false, NULL, NULL),
  (15, 'lease_expires_at','pg_catalog', 'timestamptz', 'YES', false, NULL, NULL),
  (16, 'attempt_count',   'pg_catalog', 'int4',        'NO',  true,  32,   0);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_analyses'
  ),
  16::bigint,
  'file_analyses has exactly 16 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_analyses'
  ),
  ARRAY[
    'id',
    'file_id',
    'service_code',
    'status',
    'engine_version',
    'total_pages',
    'summary',
    'error_code',
    'error_message',
    'started_at',
    'completed_at',
    'created_at',
    'updated_at',
    'worker_id',
    'lease_expires_at',
    'attempt_count'
  ]::text[],
  'file_analyses has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_file_analysis_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'file_analyses'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (
        actual.column_default IS NOT NULL
      ) = expected.has_default
      AND actual.numeric_precision
        IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM expected.numeric_scale
  ),
  16::bigint,
  'all file-analysis columns match type, nullability, default presence, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_analyses'
      AND column_name IN (
        'submission_id',
        'order_id',
        'page_number',
        'coverage_tier_id',
        'unit_price',
        'subtotal_amount'
      )
  ),
  0::bigint,
  'file_analyses does not duplicate submission, page-analysis, or pricing fields'
);

-- ============================================================
-- EXACT DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT position(
      'gen_random_uuid()'
      IN replace(lower(column_default), 'public.', '')
    ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_analyses'
      AND column_name = 'id'
  ),
  'id defaults to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT position(
      '''queued'''
      IN lower(column_default)
    ) > 0
      AND position(
        'analysis_status'
        IN lower(column_default)
      ) > 0
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_analyses'
      AND column_name = 'status'
  ),
  'status defaults to queued analysis_status'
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
      AND table_name = 'file_analyses'
      AND column_name = 'summary'
  ),
  'summary defaults to an empty JSON object'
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
      AND table_name = 'file_analyses'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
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
      AND table_name = 'file_analyses'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- EXACT PRIMARY KEY
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'file_analyses_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.file_analyses'::regclass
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

-- ============================================================
-- EXACT UNIQUE CONSTRAINT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'file_analyses_file_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.file_analyses'::regclass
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
      ) = ARRAY['file_id']::text[]
  ),
  'unique constraint is exactly file_id'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'file_analyses has exactly one UNIQUE constraint'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW file_analysis_fk_catalog AS
SELECT
  constraint_record.conname,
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
    'public.file_analyses'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM file_analysis_fk_catalog
    WHERE conname = 'file_analyses_file_fkey'
      AND confrelid = 'public.order_files'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['file_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'file foreign key has the exact ON DELETE RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM file_analysis_fk_catalog
    WHERE conname = 'file_analyses_service_fkey'
      AND confrelid = 'public.services'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['service_code']::text[]
      AND parent_columns = ARRAY['code']::text[]
  ),
  'service foreign key has the exact ON DELETE RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM file_analysis_fk_catalog
  ),
  2::bigint,
  'file_analyses has exactly two foreign keys'
);

-- ============================================================
-- EXACT CHECK CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND conname = 'file_analyses_total_pages_check'
      AND contype = 'c'
      AND position(
        'total_pages IS NULL'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'total_pages >'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'positive total-pages constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND conname = 'file_analyses_completed_at_check'
      AND contype = 'c'
      AND position(
        'completed'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'completed_at IS NOT NULL'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'completed status requires completed_at'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND conname = 'file_analyses_failed_error_check'
      AND contype = 'c'
      AND position(
        'failed'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'error_code IS NOT NULL'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'error_message IS NOT NULL'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'failed status requires an error code or error message'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND conname = 'file_analyses_completed_engine_check'
      AND contype = 'c'
      AND position(
        'completed'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        'engine_version IS NOT NULL'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'completed analysis requires an engine version'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.file_analyses'::regclass
      AND contype = 'c'
  ),
  7::bigint,
  'file_analyses has exactly seven CHECK constraints including durable worker ownership'
);

-- ============================================================
-- EXACT AUTOMATIC INDEX CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      indexname
      ORDER BY indexname
    )::text[]
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'file_analyses'
  ),
  ARRAY[
    'file_analyses_durable_queue_order_idx',
    'file_analyses_file_key',
    'file_analyses_pkey'
  ]::text[],
  'only the primary-key, unique-file, and durable queued-order indexes exist'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
        'set_file_analyses_updated_at'
      AND trigger_record.tgrelid =
        'public.file_analyses'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgtype = 19
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
  ),
  'updated_at trigger is exactly BEFORE UPDATE FOR EACH ROW'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid = 'public.file_analyses'::regclass
      AND tgname = 'set_file_analyses_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one named file-analysis updated_at trigger exists'
);

-- ============================================================
-- CONFLICT-SAFE SERVICE PREREQUISITES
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
  estimate_mode,
  is_provisional,
  sort_order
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
  'queue_based',
  true,
  10
),
(
  'colored_print',
  'Colored Print',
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
  'queue_based',
  true,
  20
),
(
  'book_binding',
  'Book Binding',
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
  'queue_based',
  true,
  30
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
      AND allows_registered_orders = true
      AND allows_walk_in_orders = true
      AND requires_afa = true
      AND queue_lane = 'standard'
      AND estimate_mode = 'queue_based'
  ),
  3::bigint,
  'all three AFA service prerequisites match their contracts'
);

-- ============================================================
-- CONFLICT-SAFE OWNERSHIP PREREQUISITES
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000100001',
  'File Analysis Regression Branch 010',
  'File Analysis Regression Address 010',
  true
)
ON CONFLICT DO NOTHING;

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
  '00000000-0000-0000-0000-000000100002',
  'authenticated',
  'authenticated',
  'swiftpress-file-analysis-test-010@example.invalid',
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
  '00000000-0000-0000-0000-000000100002',
  'File Analysis Customer 010',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000100002'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'file-analysis test customer matches the customer contract'
);

-- ============================================================
-- SUBMISSION PREREQUISITES
-- ============================================================

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  paper_size,
  quantity,
  calculation_snapshot
)
VALUES
(
  '00000000-0000-0000-0000-000000100101',
  '00000000-0000-0000-0000-000000100001',
  '00000000-0000-0000-0000-000000100002',
  'bw_print',
  'registered',
  'a4',
  1,
  '{"source":"test_010","service":"bw_print"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000100102',
  '00000000-0000-0000-0000-000000100001',
  '00000000-0000-0000-0000-000000100002',
  'colored_print',
  'registered',
  'a4',
  1,
  '{"source":"test_010","service":"colored_print"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000100103',
  '00000000-0000-0000-0000-000000100001',
  '00000000-0000-0000-0000-000000100002',
  'book_binding',
  'registered',
  'a4',
  1,
  '{"source":"test_010","service":"book_binding"}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000100101',
      '00000000-0000-0000-0000-000000100102',
      '00000000-0000-0000-0000-000000100103'
    )
      AND order_type = 'registered'
      AND service_code IN (
        'bw_print',
        'colored_print',
        'book_binding'
      )
  ),
  3::bigint,
  'all three AFA submission prerequisites exist'
);

-- ============================================================
-- FILE PREREQUISITES
-- ============================================================

INSERT INTO public.order_files (
  id,
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path,
  page_count,
  validation_status,
  preview_generated_at
)
VALUES
(
  '00000000-0000-0000-0000-000000101001',
  '00000000-0000-0000-0000-000000100101',
  1,
  'registered',
  'queued-file-010.pdf',
  'application/pdf',
  'pdf',
  1001,
  'private-order-files',
  'test/010/queued-file.pdf',
  1,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101002',
  '00000000-0000-0000-0000-000000100101',
  2,
  'registered',
  'processing-file-010.pdf',
  'application/pdf',
  'pdf',
  1002,
  'private-order-files',
  'test/010/processing-file.pdf',
  2,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101003',
  '00000000-0000-0000-0000-000000100101',
  3,
  'registered',
  'completed-file-010.pdf',
  'application/pdf',
  'pdf',
  1003,
  'private-order-files',
  'test/010/completed-file.pdf',
  3,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101004',
  '00000000-0000-0000-0000-000000100101',
  4,
  'registered',
  'failed-code-file-010.pdf',
  'application/pdf',
  'pdf',
  1004,
  'private-order-files',
  'test/010/failed-code-file.pdf',
  4,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101005',
  '00000000-0000-0000-0000-000000100101',
  5,
  'registered',
  'failed-message-file-010.pdf',
  'application/pdf',
  'pdf',
  1005,
  'private-order-files',
  'test/010/failed-message-file.pdf',
  5,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101006',
  '00000000-0000-0000-0000-000000100101',
  6,
  'registered',
  'updated-file-010.pdf',
  'application/pdf',
  'pdf',
  1006,
  'private-order-files',
  'test/010/updated-file.pdf',
  6,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101007',
  '00000000-0000-0000-0000-000000100101',
  7,
  'registered',
  'rejection-file-010.pdf',
  'application/pdf',
  'pdf',
  1007,
  'private-order-files',
  'test/010/rejection-file.pdf',
  7,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101008',
  '00000000-0000-0000-0000-000000100102',
  1,
  'registered',
  'colored-file-010.pdf',
  'application/pdf',
  'pdf',
  1008,
  'private-order-files',
  'test/010/colored-file.pdf',
  8,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000101009',
  '00000000-0000-0000-0000-000000100103',
  1,
  'registered',
  'binding-file-010.pdf',
  'application/pdf',
  'pdf',
  1009,
  'private-order-files',
  'test/010/binding-file.pdf',
  9,
  'valid',
  now()
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE id IN (
      '00000000-0000-0000-0000-000000101001',
      '00000000-0000-0000-0000-000000101002',
      '00000000-0000-0000-0000-000000101003',
      '00000000-0000-0000-0000-000000101004',
      '00000000-0000-0000-0000-000000101005',
      '00000000-0000-0000-0000-000000101006',
      '00000000-0000-0000-0000-000000101007',
      '00000000-0000-0000-0000-000000101008',
      '00000000-0000-0000-0000-000000101009'
    )
      AND validation_status = 'valid'
      AND deleted_at IS NULL
  ),
  9::bigint,
  'all nine file-analysis prerequisites are valid active files'
);

-- ============================================================
-- VALID ANALYSIS LIFECYCLE ROWS
-- ============================================================

INSERT INTO public.file_analyses (
  file_id,
  service_code
)
VALUES (
  '00000000-0000-0000-0000-000000101001',
  'bw_print'
);

INSERT INTO public.file_analyses (
  file_id,
  service_code,
  status,
  started_at
)
VALUES (
  '00000000-0000-0000-0000-000000101002',
  'bw_print',
  'processing',
  now()
);

INSERT INTO public.file_analyses (
  file_id,
  service_code,
  status,
  engine_version,
  total_pages,
  summary,
  started_at,
  completed_at
)
VALUES (
  '00000000-0000-0000-0000-000000101003',
  'bw_print',
  'completed',
  'swiftpress-afa-test-1.0',
  3,
  '{
    "source": "test_010",
    "result": "completed"
  }'::jsonb,
  now() - interval '1 minute',
  now()
);

INSERT INTO public.file_analyses (
  file_id,
  service_code,
  status,
  error_code,
  started_at
)
VALUES (
  '00000000-0000-0000-0000-000000101004',
  'bw_print',
  'failed',
  'UNREADABLE_DOCUMENT',
  now()
);

INSERT INTO public.file_analyses (
  file_id,
  service_code,
  status,
  error_message,
  started_at
)
VALUES (
  '00000000-0000-0000-0000-000000101005',
  'bw_print',
  'failed',
  'The analysis engine could not interpret the document.',
  now()
);

INSERT INTO public.file_analyses (
  file_id,
  service_code,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000101006',
  'bw_print',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

INSERT INTO public.file_analyses (
  file_id,
  service_code
)
VALUES (
  '00000000-0000-0000-0000-000000101009',
  'book_binding'
);

-- ============================================================
-- DEFAULT AND VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101001'
  ),
  'file analysis receives a generated UUID'
);

SELECT is(
  (
    SELECT status
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101001'
  ),
  'queued'::public.analysis_status,
  'file analysis defaults to queued'
);

SELECT is(
  (
    SELECT summary
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101001'
  ),
  '{}'::jsonb,
  'file analysis summary defaults to an empty JSON object'
);

SELECT ok(
  (
    SELECT created_at = now()
      AND updated_at = now()
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101001'
  ),
  'file-analysis timestamps default to now()'
);

SELECT is(
  (
    SELECT status
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101002'
  ),
  'processing'::public.analysis_status,
  'processing analysis is accepted'
);

SELECT ok(
  (
    SELECT
      status = 'completed'
      AND engine_version = 'swiftpress-afa-test-1.0'
      AND total_pages = 3
      AND completed_at IS NOT NULL
      AND summary @> '{"result":"completed"}'::jsonb
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101003'
  ),
  'completed analysis preserves engine, page-count, summary, and completion timestamp'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.file_analyses
    WHERE file_id IN (
      '00000000-0000-0000-0000-000000101004',
      '00000000-0000-0000-0000-000000101005'
    )
      AND status = 'failed'
      AND (
        error_code IS NOT NULL
        OR error_message IS NOT NULL
      )
  ),
  2::bigint,
  'failed analyses are accepted with either error code or error message'
);

-- ============================================================
-- UNIQUE FILE REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code
    )
    VALUES (
      '00000000-0000-0000-0000-000000101001',
      'bw_print'
    )
  $$,
  '23505',
  NULL::text,
  'one file cannot have duplicate file-level analysis rows'
);

-- ============================================================
-- TOTAL-PAGES REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code,
      total_pages
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'bw_print',
      0
    )
  $$,
  '23514',
  NULL::text,
  'total_pages rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code,
      total_pages
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'bw_print',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'total_pages rejects negative values'
);

-- ============================================================
-- COMPLETED-RESULT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code,
      status,
      engine_version,
      total_pages
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'bw_print',
      'completed',
      'swiftpress-afa-test-1.0',
      7
    )
  $$,
  '23514',
  NULL::text,
  'completed analysis requires completed_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code,
      status,
      total_pages,
      completed_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'bw_print',
      'completed',
      7,
      now()
    )
  $$,
  '23514',
  NULL::text,
  'completed analysis requires an engine version'
);

-- ============================================================
-- FAILED-RESULT REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code,
      status,
      started_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'bw_print',
      'failed',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'failed analysis requires an error code or error message'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code
    )
    VALUES (
      '00000000-0000-0000-0000-000000109999',
      'bw_print'
    )
  $$,
  '23503',
  NULL::text,
  'unknown files are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      file_id,
      service_code
    )
    VALUES (
      '00000000-0000-0000-0000-000000101007',
      'unknown_service_010'
    )
  $$,
  '23503',
  NULL::text,
  'unknown services are rejected'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_files
    WHERE id =
      '00000000-0000-0000-0000-000000101001'
  $$,
  '23503',
  NULL::text,
  'referenced order files cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.services
    WHERE code = 'book_binding'
  $$,
  '23503',
  NULL::text,
  'referenced AFA services cannot be deleted'
);

-- ============================================================
-- UPDATED_AT BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT updated_at
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101006'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.file_analyses
SET updated_at =
  '1999-01-01 00:00:00+00'
WHERE file_id =
  '00000000-0000-0000-0000-000000101006';

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101006'
  ),
  'database trigger overrides a caller-supplied stale updated_at value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.file_analyses
    WHERE file_id =
      '00000000-0000-0000-0000-000000101006'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;
