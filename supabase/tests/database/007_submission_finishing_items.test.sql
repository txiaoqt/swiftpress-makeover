BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass(
    'public.submission_finishing_items'
  ) IS NOT NULL,
  'submission_finishing_items table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COMPLETE EIGHT-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_finishing_item_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer
) ON COMMIT DROP;

INSERT INTO expected_finishing_item_columns (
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
  (1, 'id',                 'pg_catalog', 'uuid',        'NO',  true,  NULL, NULL),
  (2, 'submission_id',      'pg_catalog', 'uuid',        'NO',  false, NULL, NULL),
  (3, 'finishing_code',     'pg_catalog', 'text',        'NO',  false, NULL, NULL),
  (4, 'quantity',           'pg_catalog', 'int4',        'NO',  true,  32,   0),
  (5, 'target_file_id',     'pg_catalog', 'uuid',        'YES', false, NULL, NULL),
  (6, 'target_page_number', 'pg_catalog', 'int4',        'YES', false, 32,   0),
  (7, 'created_at',         'pg_catalog', 'timestamptz', 'NO',  true,  NULL, NULL),
  (8, 'updated_at',         'pg_catalog', 'timestamptz', 'NO',  true,  NULL, NULL);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_finishing_items'
  ),
  8::bigint,
  'submission_finishing_items has exactly eight columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_finishing_items'
  ),
  ARRAY[
    'id',
    'submission_id',
    'finishing_code',
    'quantity',
    'target_file_id',
    'target_page_number',
    'created_at',
    'updated_at'
  ]::text[],
  'submission_finishing_items has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_finishing_item_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name =
        'submission_finishing_items'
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
  8::bigint,
  'all finishing-item columns match schema, type, nullability, defaults, precision, and scale'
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
      AND table_name = 'submission_finishing_items'
      AND column_name = 'id'
  ),
  'id default calls gen_random_uuid()'
);

SELECT ok(
  (
    SELECT replace(
      lower(column_default),
      '::integer',
      ''
    ) = '1'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'submission_finishing_items'
      AND column_name = 'quantity'
  ),
  'quantity defaults to one'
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
      AND table_name = 'submission_finishing_items'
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
      AND table_name = 'submission_finishing_items'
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
        'submission_finishing_items_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.submission_finishing_items'::regclass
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
-- EXACT FOREIGN KEYS
-- ============================================================

CREATE TEMP VIEW finishing_item_fk_catalog AS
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
    'public.submission_finishing_items'::regclass;

SELECT ok(
  EXISTS (
    SELECT 1
    FROM finishing_item_fk_catalog
    WHERE conname =
        'submission_finishing_items_submission_fkey'
      AND confrelid =
        'public.order_submissions'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['submission_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'submission foreign key has the exact RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM finishing_item_fk_catalog
    WHERE conname =
        'submission_finishing_items_finishing_fkey'
      AND confrelid =
        'public.finishing_options'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['finishing_code']::text[]
      AND parent_columns =
        ARRAY['code']::text[]
  ),
  'finishing-option foreign key has the exact RESTRICT contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM finishing_item_fk_catalog
    WHERE conname =
        'submission_finishing_items_target_file_fkey'
      AND confrelid =
        'public.order_files'::regclass
      AND confdeltype = 'r'
      AND child_columns =
        ARRAY['target_file_id']::text[]
      AND parent_columns =
        ARRAY['id']::text[]
  ),
  'target-file foreign key has the exact RESTRICT contract'
);

SELECT is(
  (
    SELECT count(*)
    FROM finishing_item_fk_catalog
  ),
  3::bigint,
  'submission_finishing_items has exactly three foreign keys'
);

-- ============================================================
-- CHECK-CONSTRAINT EXISTENCE
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_finishing_items'::regclass
      AND conname =
        'submission_finishing_items_quantity_check'
      AND contype = 'c'
  ),
  'positive-quantity constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_finishing_items'::regclass
      AND conname =
        'submission_finishing_items_target_page_check'
      AND contype = 'c'
  ),
  'positive nullable target-page constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_finishing_items'::regclass
      AND conname =
        'submission_finishing_items_target_shape_check'
      AND contype = 'c'
  ),
  'finishing target-shape constraint exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.submission_finishing_items'::regclass
      AND contype = 'c'
  ),
  3::bigint,
  'submission_finishing_items has exactly three CHECK constraints'
);

-- ============================================================
-- EXACT PARTIAL UNIQUE INDEXES
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'submission_single_finishing_uidx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.submission_finishing_items'::regclass
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 2
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'submission_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'finishing_code'
      AND index_record.indpred IS NOT NULL
      AND position(
        'finishing_code'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'staple'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'folder'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'lamination'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) = 0
  ),
  'shared-finishing partial unique index is exact'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid =
        index_record.indexrelid
    WHERE index_class.relname =
        'submission_lamination_target_uidx'
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_record.indrelid =
        'public.submission_finishing_items'::regclass
      AND index_record.indisunique = true
      AND index_record.indnkeyatts = 3
      AND pg_get_indexdef(
        index_record.indexrelid,
        1,
        true
      ) = 'submission_id'
      AND pg_get_indexdef(
        index_record.indexrelid,
        2,
        true
      ) = 'target_file_id'
      AND lower(
        regexp_replace(
          pg_get_indexdef(
            index_record.indexrelid,
            3,
            true
          ),
          '\s+',
          '',
          'g'
        )
      ) = 'coalesce(target_page_number,0)'
      AND index_record.indpred IS NOT NULL
      AND position(
        'finishing_code'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'lamination'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) > 0
      AND position(
        'staple'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) = 0
      AND position(
        'folder'
        IN pg_get_expr(
          index_record.indpred,
          index_record.indrelid
        )
      ) = 0
  ),
  'Lamination-target partial unique index is exact'
);

-- ============================================================
-- EXACT UPDATED_AT TRIGGER
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgname =
        'set_submission_finishing_items_updated_at'
      AND trigger_record.tgrelid =
        'public.submission_finishing_items'::regclass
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
    WHERE tgrelid =
        'public.submission_finishing_items'::regclass
      AND tgname =
        'set_submission_finishing_items_updated_at'
      AND NOT tgisinternal
  ),
  1::bigint,
  'exactly one finishing-item updated_at trigger exists'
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
      AND is_active = true
      AND queue_lane = 'standard'
  ),
  1::bigint,
  'B&W service prerequisite matches its contract'
);

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis
)
VALUES
  ('staple', 'Staple', 'per_copy'),
  ('folder', 'Folder', 'manual_quantity'),
  ('lamination', 'Lamination', 'per_selected_piece')
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.finishing_options
    WHERE
      (
        code = 'staple'
        AND charging_basis = 'per_copy'
      )
      OR
      (
        code = 'folder'
        AND charging_basis = 'manual_quantity'
      )
      OR
      (
        code = 'lamination'
        AND charging_basis = 'per_selected_piece'
      )
  ),
  3::bigint,
  'all three finishing options match their charging bases'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000070001',
  'Finishing Regression Branch 007',
  'Finishing Regression Address 007',
  true
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000070001'
      AND name =
        'Finishing Regression Branch 007'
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
  '00000000-0000-0000-0000-000000070002',
  'authenticated',
  'authenticated',
  'swiftpress-finishing-test-007@example.invalid',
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
  '00000000-0000-0000-0000-000000070002',
  'Finishing Regression Customer 007',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000070002'
      AND full_name =
        'Finishing Regression Customer 007'
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  1::bigint,
  'test customer matches its contract'
);

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  quantity,
  total_pages,
  calculation_snapshot
)
VALUES
(
  '00000000-0000-0000-0000-000000070101',
  '00000000-0000-0000-0000-000000070001',
  '00000000-0000-0000-0000-000000070002',
  'bw_print',
  'registered',
  3,
  5,
  '{"source":"test_007","submission":1}'::jsonb
),
(
  '00000000-0000-0000-0000-000000070102',
  '00000000-0000-0000-0000-000000070001',
  '00000000-0000-0000-0000-000000070002',
  'bw_print',
  'registered',
  2,
  2,
  '{"source":"test_007","submission":2}'::jsonb
),
(
  '00000000-0000-0000-0000-000000070103',
  '00000000-0000-0000-0000-000000070001',
  '00000000-0000-0000-0000-000000070002',
  'bw_print',
  'registered',
  1,
  1,
  '{"source":"test_007","submission":3}'::jsonb
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions
    WHERE id IN (
      '00000000-0000-0000-0000-000000070101',
      '00000000-0000-0000-0000-000000070102',
      '00000000-0000-0000-0000-000000070103'
    )
      AND branch_id =
        '00000000-0000-0000-0000-000000070001'
      AND customer_id =
        '00000000-0000-0000-0000-000000070002'
      AND service_code = 'bw_print'
      AND order_type = 'registered'
  ),
  3::bigint,
  'test submissions match their contracts'
);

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
  validation_status
)
VALUES
(
  '00000000-0000-0000-0000-000000070201',
  '00000000-0000-0000-0000-000000070101',
  1,
  'registered',
  'finishing-document-1.pdf',
  'application/pdf',
  'pdf',
  2048,
  'private-order-files',
  'test/007/finishing-document-1.pdf',
  5,
  'valid'
),
(
  '00000000-0000-0000-0000-000000070202',
  '00000000-0000-0000-0000-000000070101',
  2,
  'registered',
  'finishing-image-1.jpg',
  'image/jpeg',
  'jpg',
  1024,
  'private-order-files',
  'test/007/finishing-image-1.jpg',
  1,
  'valid'
),
(
  '00000000-0000-0000-0000-000000070203',
  '00000000-0000-0000-0000-000000070102',
  1,
  'registered',
  'finishing-document-2.pdf',
  'application/pdf',
  'pdf',
  1024,
  'private-order-files',
  'test/007/finishing-document-2.pdf',
  2,
  'valid'
),
(
  '00000000-0000-0000-0000-000000070204',
  '00000000-0000-0000-0000-000000070103',
  1,
  'registered',
  'finishing-document-3.pdf',
  'application/pdf',
  'pdf',
  1024,
  'private-order-files',
  'test/007/finishing-document-3.pdf',
  2,
  'valid'
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000070201'
        AND submission_id =
          '00000000-0000-0000-0000-000000070101'
        AND extension = 'pdf'
        AND page_count = 5
        AND validation_status = 'valid'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000070202'
        AND submission_id =
          '00000000-0000-0000-0000-000000070101'
        AND extension = 'jpg'
        AND page_count = 1
        AND validation_status = 'valid'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000070203'
        AND submission_id =
          '00000000-0000-0000-0000-000000070102'
        AND extension = 'pdf'
        AND page_count = 2
        AND validation_status = 'valid'
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000070204'
        AND submission_id =
          '00000000-0000-0000-0000-000000070103'
        AND extension = 'pdf'
        AND page_count = 2
        AND validation_status = 'valid'
      )
  ),
  4::bigint,
  'test order files match their exact submission and file contracts'
);

-- ============================================================
-- DEFAULT BEHAVIOR
-- ============================================================

INSERT INTO public.submission_finishing_items (
  submission_id,
  finishing_code
)
VALUES (
  '00000000-0000-0000-0000-000000070103',
  'folder'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  1::bigint,
  'exactly one default fixture exists'
);

SELECT ok(
  (
    SELECT id IS NOT NULL
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  'id default generates a UUID'
);

SELECT is(
  (
    SELECT quantity
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  1,
  'quantity defaults to one'
);

SELECT ok(
  (
    SELECT
      target_file_id IS NULL
      AND target_page_number IS NULL
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  'shared-finishing target columns default to null'
);

SELECT ok(
  (
    SELECT created_at = now()
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  'created_at defaults to now()'
);

SELECT ok(
  (
    SELECT updated_at = now()
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070103'
      AND finishing_code = 'folder'
  ),
  'updated_at defaults to now()'
);

-- ============================================================
-- VALID SHARED AND TARGETED SELECTIONS
-- ============================================================

INSERT INTO public.submission_finishing_items (
  submission_id,
  finishing_code,
  quantity
)
VALUES
(
  '00000000-0000-0000-0000-000000070101',
  'staple',
  3
),
(
  '00000000-0000-0000-0000-000000070102',
  'staple',
  2
),
(
  '00000000-0000-0000-0000-000000070101',
  'folder',
  2
);

INSERT INTO public.submission_finishing_items (
  submission_id,
  finishing_code,
  quantity,
  target_file_id,
  target_page_number
)
VALUES
(
  '00000000-0000-0000-0000-000000070101',
  'lamination',
  1,
  '00000000-0000-0000-0000-000000070201',
  2
),
(
  '00000000-0000-0000-0000-000000070101',
  'lamination',
  1,
  '00000000-0000-0000-0000-000000070202',
  NULL
),
(
  '00000000-0000-0000-0000-000000070101',
  'lamination',
  1,
  '00000000-0000-0000-0000-000000070201',
  3
),
(
  '00000000-0000-0000-0000-000000070102',
  'lamination',
  1,
  '00000000-0000-0000-0000-000000070203',
  1
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070101'
      AND finishing_code IN ('staple', 'folder')
      AND target_file_id IS NULL
      AND target_page_number IS NULL
  ),
  2::bigint,
  'valid Staple and Folder selections are accepted'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070101'
      AND finishing_code = 'lamination'
  ),
  3::bigint,
  'multiple distinct Lamination targets are accepted'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_finishing_items
    WHERE submission_id =
      '00000000-0000-0000-0000-000000070101'
      AND finishing_code = 'lamination'
      AND target_file_id =
        '00000000-0000-0000-0000-000000070202'
      AND target_page_number IS NULL
  ),
  1::bigint,
  'standalone-image Lamination may use a null page'
);

-- ============================================================
-- VALUE AND TARGET-SHAPE REJECTIONS
-- ============================================================

-- Folder intentionally isolates the generic quantity CHECK from
-- the deferred Staple-equals-submission-quantity rule.
SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000070102',
      'folder',
      0
    )
  $$,
  '23514',
  NULL::text,
  'quantity rejects zero'
);

-- Folder intentionally isolates the generic quantity CHECK from
-- the deferred Staple-equals-submission-quantity rule.
SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000070102',
      'folder',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'quantity rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'lamination',
      1,
      '00000000-0000-0000-0000-000000070204',
      0
    )
  $$,
  '23514',
  NULL::text,
  'target page rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'lamination',
      1,
      '00000000-0000-0000-0000-000000070204',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'target page rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'staple',
      1,
      '00000000-0000-0000-0000-000000070204'
    )
  $$,
  '23514',
  NULL::text,
  'Staple rejects a target file'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'staple',
      1,
      1
    )
  $$,
  '23514',
  NULL::text,
  'Staple rejects a target page'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000070102',
      'folder',
      1,
      '00000000-0000-0000-0000-000000070203'
    )
  $$,
  '23514',
  NULL::text,
  'Folder rejects a target file'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070102',
      'folder',
      1,
      1
    )
  $$,
  '23514',
  NULL::text,
  'Folder rejects a target page'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'lamination',
      1
    )
  $$,
  '23514',
  NULL::text,
  'Lamination requires a target file'
);

-- ============================================================
-- UNIQUENESS REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000070101',
      'staple',
      3
    )
  $$,
  '23505',
  NULL::text,
  'one submission cannot have duplicate Staple rows'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000070101',
      'folder',
      1
    )
  $$,
  '23505',
  NULL::text,
  'one submission cannot have duplicate Folder rows'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070101',
      'lamination',
      1,
      '00000000-0000-0000-0000-000000070201',
      2
    )
  $$,
  '23505',
  NULL::text,
  'duplicate Lamination file-and-page targets are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070101',
      'lamination',
      1,
      '00000000-0000-0000-0000-000000070202',
      NULL
    )
  $$,
  '23505',
  NULL::text,
  'duplicate null-page Lamination targets are rejected'
);

-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000079999',
      'folder',
      1
    )
  $$,
  '23503',
  NULL::text,
  'unknown submissions are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.submission_finishing_items (
      submission_id,
      finishing_code,
      quantity,
      target_file_id,
      target_page_number
    )
    VALUES (
      '00000000-0000-0000-0000-000000070103',
      'lamination',
      1,
      '00000000-0000-0000-0000-000000079999',
      1
    )
  $$,
  '23503',
  NULL::text,
  'unknown target files are rejected'
);

-- ============================================================
-- BEHAVIORAL DELETE RESTRICTIONS
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000070103'
  $$,
  '23503',
  NULL::text,
  'referenced submissions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.finishing_options
    WHERE code = 'folder'
  $$,
  '23503',
  NULL::text,
  'referenced finishing options cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.order_files
    WHERE id =
      '00000000-0000-0000-0000-000000070201'
  $$,
  '23503',
  NULL::text,
  'referenced Lamination target files cannot be deleted'
);

-- ============================================================
-- SNAPSHOT-SAFE UPDATED_AT BEHAVIOR
-- ============================================================

INSERT INTO public.submission_finishing_items (
  id,
  submission_id,
  finishing_code,
  quantity,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000070301',
  '00000000-0000-0000-0000-000000070103',
  'staple',
  1,
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.submission_finishing_items
    WHERE id =
      '00000000-0000-0000-0000-000000070301'
  ),
  1::bigint,
  'exactly one dedicated updated_at fixture exists'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.submission_finishing_items
    WHERE id =
      '00000000-0000-0000-0000-000000070301'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at fixture stores its original timestamp'
);

UPDATE public.submission_finishing_items
SET updated_at =
  '1999-01-01 00:00:00+00'
WHERE id =
  '00000000-0000-0000-0000-000000070301';

SELECT ok(
  (
    SELECT updated_at <>
      '1999-01-01 00:00:00+00'::timestamptz
    FROM public.submission_finishing_items
    WHERE id =
      '00000000-0000-0000-0000-000000070301'
  ),
  'database trigger overrides a stale updated_at value'
);

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.submission_finishing_items
    WHERE id =
      '00000000-0000-0000-0000-000000070301'
  ),
  'updated_at advances beyond the original timestamp'
);

SELECT * FROM finish();

ROLLBACK;