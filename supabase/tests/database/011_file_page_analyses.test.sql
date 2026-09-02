BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.file_page_analyses') IS NOT NULL,
  'file_page_analyses table exists'
);

SELECT ok(
  to_regclass('public.file_analyses') IS NOT NULL,
  'file_analyses parent table exists'
);

SELECT ok(
  to_regclass('public.coverage_tiers') IS NOT NULL,
  'coverage_tiers parent table exists'
);

-- ============================================================
-- EXACT 12-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_file_page_analysis_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  is_identity text NOT NULL,
  identity_generation text,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_file_page_analysis_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  is_identity,
  identity_generation,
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
    64,
    0
  ),
  (
    2,
    'file_analysis_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    3,
    'page_number',
    'pg_catalog',
    'int4',
    'NO',
    false,
    'NO',
    NULL,
    32,
    0
  ),
  (
    4,
    'coverage_tier_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    5,
    'tier_code_snapshot',
    'pg_catalog',
    'text',
    'YES',
    false,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    6,
    'tier_name_snapshot',
    'pg_catalog',
    'text',
    'YES',
    false,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    7,
    'has_graphic',
    'pg_catalog',
    'bool',
    'NO',
    true,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    8,
    'black_coverage_pct',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'NO',
    NULL,
    5,
    2
  ),
  (
    9,
    'colored_coverage_pct',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'NO',
    NULL,
    5,
    2
  ),
  (
    10,
    'analysis_payload',
    'pg_catalog',
    'jsonb',
    'NO',
    true,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    11,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    'NO',
    NULL,
    NULL,
    NULL
  ),
  (
    12,
    'colored_pricing_coverage_pct',
    'pg_catalog',
    'numeric',
    'YES',
    false,
    'NO',
    NULL,
    5,
    2
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_page_analyses'
  ),
  12::bigint,
  'file_page_analyses has exactly 12 columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_page_analyses'
  ),
  ARRAY[
    'id',
    'file_analysis_id',
    'page_number',
    'coverage_tier_id',
    'tier_code_snapshot',
    'tier_name_snapshot',
    'has_graphic',
    'black_coverage_pct',
    'colored_coverage_pct',
    'analysis_payload',
    'created_at',
    'colored_pricing_coverage_pct'
  ]::text[],
  'file_page_analyses has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_file_page_analysis_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'file_page_analyses'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (
        actual.column_default IS NOT NULL
      ) = expected.has_default
      AND actual.is_identity = expected.is_identity
      AND actual.identity_generation
        IS NOT DISTINCT FROM expected.identity_generation
      AND actual.numeric_precision
        IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM expected.numeric_scale
  ),
  12::bigint,
  'all page-analysis columns match type, nullability, defaults, identity, precision, and scale'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_page_analyses'
      AND column_name IN (
        'updated_at',
        'service_code',
        'status',
        'engine_version',
        'unit_amount',
        'line_amount',
        'subtotal_amount',
        'document_print_rate_id'
      )
  ),
  0::bigint,
  'file_page_analyses does not duplicate lifecycle or monetary fields'
);

-- ============================================================
-- IDENTITY AND DEFAULT CATALOG
-- ============================================================

SELECT ok(
  (
    SELECT
      is_identity = 'YES'
      AND identity_generation = 'ALWAYS'
      AND column_default IS NULL
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_page_analyses'
      AND column_name = 'id'
  ),
  'id is GENERATED ALWAYS AS IDENTITY'
);

SELECT ok(
  (
    SELECT lower(column_default) = 'false'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'file_page_analyses'
      AND column_name = 'has_graphic'
  ),
  'has_graphic defaults to false'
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
      AND table_name = 'file_page_analyses'
      AND column_name = 'analysis_payload'
  ),
  'analysis_payload defaults to an empty JSON object'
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
      AND table_name = 'file_page_analyses'
      AND column_name = 'created_at'
  ),
  'created_at defaults to now()'
);

-- ============================================================
-- EXACT PRIMARY KEY
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'file_page_analyses_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.file_page_analyses'::regclass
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
        'file_page_analyses_file_page_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid =
        'public.file_page_analyses'::regclass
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
        'file_analysis_id',
        'page_number'
      ]::text[]
  ),
  'unique constraint is exactly file_analysis_id and page_number'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND contype = 'u'
  ),
  1::bigint,
  'file_page_analyses has exactly one UNIQUE constraint'
);

-- ============================================================
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW file_page_analysis_fk_catalog AS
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
    'public.file_page_analyses'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM file_page_analysis_fk_catalog
    WHERE conname =
        'file_page_analyses_file_analysis_fkey'
      AND confrelid =
        'public.file_analyses'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['file_analysis_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'file-analysis foreign key has the exact ON DELETE RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM file_page_analysis_fk_catalog
    WHERE conname =
        'file_page_analyses_coverage_tier_fkey'
      AND confrelid =
        'public.coverage_tiers'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['coverage_tier_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'coverage-tier foreign key has the exact ON DELETE RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM file_page_analysis_fk_catalog
  ),
  2::bigint,
  'file_page_analyses has exactly two foreign keys'
);

-- ============================================================
-- EXACT CHECK CONSTRAINTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND conname =
        'file_page_analyses_page_number_check'
      AND contype = 'c'
      AND position(
        'page_number > 0'
        IN replace(
          pg_get_constraintdef(oid),
          '(0)::integer',
          '0'
        )
      ) > 0
  ),
  'page-number constraint requires a positive page number'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND conname =
        'file_page_analyses_black_coverage_check'
      AND contype = 'c'
      AND position(
        'black_coverage_pct'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        '100'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'black-coverage range constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND conname =
        'file_page_analyses_colored_coverage_check'
      AND contype = 'c'
      AND position(
        'colored_coverage_pct'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        '100'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'colored physical-coverage range constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND conname =
        'file_page_analyses_colored_pricing_coverage_pct_check'
      AND contype = 'c'
      AND position(
        'colored_pricing_coverage_pct'
        IN pg_get_constraintdef(oid)
      ) > 0
      AND position(
        '100'
        IN pg_get_constraintdef(oid)
      ) > 0
  ),
  'colored pricing-coverage range constraint exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.file_page_analyses'::regclass
      AND contype = 'c'
  ),
  4::bigint,
  'file_page_analyses has exactly four CHECK constraints'
);

-- ============================================================
-- EXACT INDEX CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      indexname
      ORDER BY indexname
    )::text[]
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'file_page_analyses'
  ),
  ARRAY[
    'file_page_analyses_file_page_key',
    'file_page_analyses_pkey',
    'file_page_analyses_tier_idx'
  ]::text[],
  'page-analysis table has exactly two automatic indexes and the tier lookup index'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    WHERE index_record.indrelid =
        'public.file_page_analyses'::regclass
      AND index_class.relname =
        'file_page_analyses_tier_idx'
      AND index_record.indisunique = false
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(
          index_record.indkey::smallint[]
        ) WITH ORDINALITY AS key_record(
          attnum,
          key_order
        )
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid =
            index_record.indrelid
          AND attribute_record.attnum =
            key_record.attnum
        WHERE key_record.attnum > 0
        ORDER BY key_record.key_order
      ) = ARRAY['coverage_tier_id']::text[]
  ),
  'tier lookup index is non-unique and exactly covers coverage_tier_id'
);

-- ============================================================
-- NO TRIGGER CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_trigger
    WHERE tgrelid =
        'public.file_page_analyses'::regclass
      AND NOT tgisinternal
  ),
  0::bigint,
  'file_page_analyses has no user-defined trigger'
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
      AND requires_afa = true
      AND queue_lane = 'standard'
      AND estimate_mode = 'queue_based'
  ),
  3::bigint,
  'all three AFA service prerequisites exist'
);

-- ============================================================
-- COVERAGE-TIER PREREQUISITES
-- ============================================================

-- This AFA fixture needs its historical Colored range. Keep the production
-- ranges isolated within this rollback-only test transaction.
UPDATE public.coverage_tiers
SET is_active = false
WHERE service_code = 'colored_print'
  AND trigger_type = 'percentage_range'
  AND is_active;

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct,
  sort_order,
  is_active,
  is_provisional
)
VALUES
(
  '00000000-0000-0000-0000-000000110201',
  'bw_print',
  'test_graphic_011',
  'Test Graphic Tier 011',
  'graphic_presence',
  NULL,
  NULL,
  11,
  true,
  true
),
(
  '00000000-0000-0000-0000-000000110202',
  'colored_print',
  'test_whole_011',
  'Test Whole Colored Tier 011',
  'percentage_range',
  50.00,
  100.00,
  12,
  true,
  true
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.coverage_tiers
    WHERE id IN (
      '00000000-0000-0000-0000-000000110201',
      '00000000-0000-0000-0000-000000110202'
    )
      AND is_active = true
  ),
  2::bigint,
  'B&W and Colored coverage-tier prerequisites exist'
);

-- ============================================================
-- OWNERSHIP PREREQUISITES
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000110001',
  'File Page Analysis Regression Branch 011',
  'File Page Analysis Regression Address 011',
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
  '00000000-0000-0000-0000-000000110002',
  'authenticated',
  'authenticated',
  'swiftpress-file-page-analysis-test-011@example.invalid',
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
  '00000000-0000-0000-0000-000000110002',
  'File Page Analysis Customer 011',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000110002'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'page-analysis customer prerequisite matches the customer contract'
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
  '00000000-0000-0000-0000-000000110101',
  '00000000-0000-0000-0000-000000110001',
  '00000000-0000-0000-0000-000000110002',
  'bw_print',
  'registered',
  'a4',
  1,
  '{"source":"test_011","service":"bw_print"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000110102',
  '00000000-0000-0000-0000-000000110001',
  '00000000-0000-0000-0000-000000110002',
  'colored_print',
  'registered',
  'a4',
  1,
  '{"source":"test_011","service":"colored_print"}'::jsonb
),
(
  '00000000-0000-0000-0000-000000110103',
  '00000000-0000-0000-0000-000000110001',
  '00000000-0000-0000-0000-000000110002',
  'book_binding',
  'registered',
  'a4',
  1,
  '{"source":"test_011","service":"book_binding"}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000110101',
      '00000000-0000-0000-0000-000000110102',
      '00000000-0000-0000-0000-000000110103'
    )
      AND order_type = 'registered'
  ),
  3::bigint,
  'all three AFA submission prerequisites exist'
);

-- ============================================================
-- ORDER-FILE PREREQUISITES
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
  '00000000-0000-0000-0000-000000111001',
  '00000000-0000-0000-0000-000000110101',
  1,
  'registered',
  'bw-page-analysis-file-011.pdf',
  'application/pdf',
  'pdf',
  1101,
  'private-order-files',
  'test/011/bw-page-analysis-file.pdf',
  2,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000111002',
  '00000000-0000-0000-0000-000000110102',
  1,
  'registered',
  'colored-page-analysis-file-011.pdf',
  'application/pdf',
  'pdf',
  1102,
  'private-order-files',
  'test/011/colored-page-analysis-file.pdf',
  2,
  'valid',
  now()
),
(
  '00000000-0000-0000-0000-000000111003',
  '00000000-0000-0000-0000-000000110103',
  1,
  'registered',
  'binding-analysis-file-011.pdf',
  'application/pdf',
  'pdf',
  1103,
  'private-order-files',
  'test/011/binding-analysis-file.pdf',
  2,
  'valid',
  now()
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE id IN (
      '00000000-0000-0000-0000-000000111001',
      '00000000-0000-0000-0000-000000111002',
      '00000000-0000-0000-0000-000000111003'
    )
      AND validation_status = 'valid'
      AND deleted_at IS NULL
  ),
  3::bigint,
  'all page-analysis file prerequisites are valid active files'
);

-- ============================================================
-- FILE-ANALYSIS PREREQUISITES
-- ============================================================

INSERT INTO public.file_analyses (
  id,
  file_id,
  service_code,
  status,
  engine_version,
  total_pages,
  summary,
  started_at,
  completed_at
)
VALUES
(
  '00000000-0000-0000-0000-000000112001',
  '00000000-0000-0000-0000-000000111001',
  'bw_print',
  'completed',
  'swiftpress-afa-test-011',
  2,
  '{"source":"test_011","service":"bw_print"}'::jsonb,
  now() - interval '1 minute',
  now()
),
(
  '00000000-0000-0000-0000-000000112002',
  '00000000-0000-0000-0000-000000111002',
  'colored_print',
  'completed',
  'swiftpress-afa-test-011',
  2,
  '{"source":"test_011","service":"colored_print"}'::jsonb,
  now() - interval '1 minute',
  now()
),
(
  '00000000-0000-0000-0000-000000112003',
  '00000000-0000-0000-0000-000000111003',
  'book_binding',
  'completed',
  'swiftpress-afa-test-011',
  2,
  '{"source":"test_011","service":"book_binding"}'::jsonb,
  now() - interval '1 minute',
  now()
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.file_analyses
    WHERE id IN (
      '00000000-0000-0000-0000-000000112001',
      '00000000-0000-0000-0000-000000112002',
      '00000000-0000-0000-0000-000000112003'
    )
      AND status = 'completed'
  ),
  3::bigint,
  'all page-analysis parent records are completed file analyses'
);

-- ============================================================
-- VALID PAGE-ANALYSIS ROWS
-- ============================================================

INSERT INTO public.file_page_analyses (
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  has_graphic,
  black_coverage_pct,
  analysis_payload
)
VALUES (
  '00000000-0000-0000-0000-000000112001',
  1,
  '00000000-0000-0000-0000-000000110201',
  'test_graphic_011',
  'Test Graphic Tier 011',
  true,
  25.50,
  '{
    "source": "test_011",
    "classification": "graphic"
  }'::jsonb
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,
  page_number
)
VALUES (
  '00000000-0000-0000-0000-000000112001',
  2
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  black_coverage_pct,
  colored_coverage_pct,
  analysis_payload
)
VALUES (
  '00000000-0000-0000-0000-000000112002',
  1,
  '00000000-0000-0000-0000-000000110202',
  'test_whole_011',
  'Test Whole Colored Tier 011',
  0.00,
  100.00,
  '{
    "source": "test_011",
    "classification": "whole"
  }'::jsonb
);

INSERT INTO public.file_page_analyses (
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  black_coverage_pct,
  colored_coverage_pct
)
VALUES (
  '00000000-0000-0000-0000-000000112002',
  2,
  '00000000-0000-0000-0000-000000110202',
  'test_whole_011',
  'Test Whole Colored Tier 011',
  100.00,
  50.00
);

-- ============================================================
-- DEFAULT AND VALID-BEHAVIOR ASSERTIONS
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.file_page_analyses
    WHERE file_analysis_id IN (
      '00000000-0000-0000-0000-000000112001',
      '00000000-0000-0000-0000-000000112002'
    )
  ),
  4::bigint,
  'four valid page-analysis rows are stored'
);

SELECT is(
  (
    SELECT count(DISTINCT id)
    FROM public.file_page_analyses
    WHERE file_analysis_id IN (
      '00000000-0000-0000-0000-000000112001',
      '00000000-0000-0000-0000-000000112002'
    )
  ),
  4::bigint,
  'identity values are automatically generated and unique'
);

SELECT ok(
  (
    SELECT
      has_graphic = true
      AND black_coverage_pct = 25.50
      AND colored_coverage_pct IS NULL
      AND tier_code_snapshot = 'test_graphic_011'
      AND tier_name_snapshot = 'Test Graphic Tier 011'
      AND analysis_payload @>
        '{"classification":"graphic"}'::jsonb
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      '00000000-0000-0000-0000-000000112001'
      AND page_number = 1
  ),
  'classified B&W page preserves tier snapshots and analysis output'
);

SELECT ok(
  (
    SELECT
      coverage_tier_id IS NULL
      AND tier_code_snapshot IS NULL
      AND tier_name_snapshot IS NULL
      AND has_graphic = false
      AND black_coverage_pct IS NULL
      AND colored_coverage_pct IS NULL
      AND analysis_payload = '{}'::jsonb
      AND created_at = now()
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      '00000000-0000-0000-0000-000000112001'
      AND page_number = 2
  ),
  'optional fields remain null and default fields are database-generated'
);

SELECT ok(
  (
    SELECT
      black_coverage_pct = 0.00
      AND colored_coverage_pct = 100.00
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      '00000000-0000-0000-0000-000000112002'
      AND page_number = 1
  ),
  'coverage percentages accept lower and upper boundaries'
);

SELECT ok(
  (
    SELECT
      black_coverage_pct = 100.00
      AND colored_coverage_pct = 50.00
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      '00000000-0000-0000-0000-000000112002'
      AND page_number = 2
  ),
  'valid non-boundary and upper-bound percentages are preserved'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.file_page_analyses
    WHERE page_number = 1
      AND file_analysis_id IN (
        '00000000-0000-0000-0000-000000112001',
        '00000000-0000-0000-0000-000000112002'
      )
  ),
  2::bigint,
  'the same page number is valid under different file analyses'
);

-- ============================================================
-- DUPLICATE PAGE REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000112001',
      1
    )
  $$,
  '23505',
  NULL::text,
  'one file analysis cannot contain duplicate page numbers'
);

-- ============================================================
-- PAGE-NUMBER REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      0
    )
  $$,
  '23514',
  NULL::text,
  'page number zero is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'negative page numbers are rejected'
);

-- ============================================================
-- BLACK-COVERAGE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      black_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      1,
      -0.01
    )
  $$,
  '23514',
  NULL::text,
  'negative black coverage is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      black_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      1,
      100.01
    )
  $$,
  '23514',
  NULL::text,
  'black coverage above 100 is rejected'
);

-- ============================================================
-- COLORED-COVERAGE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      colored_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      1,
      -0.01
    )
  $$,
  '23514',
  NULL::text,
  'negative colored coverage is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      colored_coverage_pct
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      1,
      100.01
    )
  $$,
  '23514',
  NULL::text,
  'colored coverage above 100 is rejected'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000119999',
      1
    )
  $$,
  '23503',
  NULL::text,
  'unknown file analyses are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      coverage_tier_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000112003',
      1,
      '00000000-0000-0000-0000-000000119998'
    )
  $$,
  '23503',
  NULL::text,
  'unknown coverage tiers are rejected'
);

-- ============================================================
-- DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.file_analyses
    WHERE id =
      '00000000-0000-0000-0000-000000112001'
  $$,
  '23503',
  NULL::text,
  'referenced file analyses cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.coverage_tiers
    WHERE id =
      '00000000-0000-0000-0000-000000110201'
  $$,
  '23503',
  NULL::text,
  'referenced coverage tiers cannot be deleted'
);

SELECT * FROM finish();

ROLLBACK;
