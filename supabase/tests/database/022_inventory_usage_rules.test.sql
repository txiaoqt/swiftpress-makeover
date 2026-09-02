BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.inventory_usage_rules') IS NOT NULL,
  'inventory_usage_rules table exists'
);

SELECT ok(
  to_regclass('public.services') IS NOT NULL,
  'services dependency exists'
);

SELECT ok(
  to_regclass('public.inventory_items') IS NOT NULL,
  'inventory_items dependency exists'
);

SELECT ok(
  to_regclass('public.coverage_tiers') IS NOT NULL,
  'coverage_tiers dependency exists'
);

SELECT ok(
  to_regclass('public.photo_print_options') IS NOT NULL,
  'photo_print_options dependency exists'
);

SELECT ok(
  to_regclass('public.finishing_options') IS NOT NULL,
  'finishing_options dependency exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_materials') IS NOT NULL,
  'tarpaulin_materials dependency exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_addon_options') IS NOT NULL,
  'tarpaulin_addon_options dependency exists'
);

SELECT ok(
  to_regprocedure('gen_random_uuid()') IS NOT NULL,
  'gen_random_uuid dependency exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at dependency exists'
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
      AND type_record.typname = 'paper_size'
  ),
  ARRAY[
    'short',
    'long',
    'a4',
    'a5'
  ]::text[],
  'paper_size contains exactly the approved labels'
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
      AND type_record.typname = 'photo_material'
  ),
  ARRAY[
    'glossy',
    'matte'
  ]::text[],
  'photo_material contains exactly the approved labels'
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
      AND type_record.typname = 'inventory_consumption_basis'
  ),
  ARRAY[
    'per_printed_page',
    'per_printed_piece',
    'per_copy',
    'per_order',
    'per_selected_item',
    'per_package',
    'per_square_foot',
    'per_linear_foot',
    'per_eyelet'
  ]::text[],
  'inventory_consumption_basis contains exactly the approved labels'
);

-- ============================================================
-- EXACT SEVENTEEN-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_inventory_usage_rule_columns (
  ordinal_position integer PRIMARY KEY,
  column_name text NOT NULL UNIQUE,
  udt_schema text NOT NULL,
  udt_name text NOT NULL,
  is_nullable text NOT NULL,
  has_default boolean NOT NULL,
  numeric_precision integer,
  numeric_scale integer,
  is_identity text NOT NULL,
  identity_generation text,
  is_generated text NOT NULL
) ON COMMIT DROP;

INSERT INTO expected_inventory_usage_rule_columns (
  ordinal_position,
  column_name,
  udt_schema,
  udt_name,
  is_nullable,
  has_default,
  numeric_precision,
  numeric_scale,
  is_identity,
  identity_generation,
  is_generated
)
VALUES
  (1, 'id', 'pg_catalog', 'uuid', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER'),
  (2, 'service_code', 'pg_catalog', 'text', 'NO', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (3, 'inventory_item_id', 'pg_catalog', 'uuid', 'NO', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (4, 'paper_size', 'public', 'paper_size', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (5, 'coverage_tier_id', 'pg_catalog', 'uuid', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (6, 'photo_option_id', 'pg_catalog', 'uuid', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (7, 'photo_material', 'public', 'photo_material', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (8, 'finishing_code', 'pg_catalog', 'text', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (9, 'tarpaulin_material_id', 'pg_catalog', 'uuid', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (10, 'tarpaulin_addon_code', 'pg_catalog', 'text', 'YES', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (11, 'consumption_basis', 'public', 'inventory_consumption_basis', 'NO', false, NULL, NULL, 'NO', NULL, 'NEVER'),
  (12, 'quantity_per_unit', 'pg_catalog', 'numeric', 'NO', true, 14, 4, 'NO', NULL, 'NEVER'),
  (13, 'formula_parameters', 'pg_catalog', 'jsonb', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER'),
  (14, 'is_active', 'pg_catalog', 'bool', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER'),
  (15, 'is_provisional', 'pg_catalog', 'bool', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER'),
  (16, 'created_at', 'pg_catalog', 'timestamptz', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER'),
  (17, 'updated_at', 'pg_catalog', 'timestamptz', 'NO', true, NULL, NULL, 'NO', NULL, 'NEVER');

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
  ),
  17::bigint,
  'inventory_usage_rules has exactly seventeen columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
  ),
  ARRAY[
    'id',
    'service_code',
    'inventory_item_id',
    'paper_size',
    'coverage_tier_id',
    'photo_option_id',
    'photo_material',
    'finishing_code',
    'tarpaulin_material_id',
    'tarpaulin_addon_code',
    'consumption_basis',
    'quantity_per_unit',
    'formula_parameters',
    'is_active',
    'is_provisional',
    'created_at',
    'updated_at'
  ]::text[],
  'inventory_usage_rules has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_inventory_usage_rule_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'inventory_usage_rules'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (actual.column_default IS NOT NULL) = expected.has_default
      AND actual.numeric_precision
        IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM expected.numeric_scale
      AND actual.is_identity = expected.is_identity
      AND actual.identity_generation
        IS NOT DISTINCT FROM expected.identity_generation
      AND actual.is_generated = expected.is_generated
  ),
  17::bigint,
  'all columns match the approved type, precision, scale, nullability, default-presence, identity, and generation contract'
);

SELECT ok(
  (
    SELECT regexp_replace(
      replace(
        replace(lower(column_default), 'extensions.', ''),
        'pg_catalog.',
        ''
      ),
      '[[:space:]]',
      '',
      'g'
    ) = 'gen_random_uuid()'
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name = 'id'
  ),
  'id defaults exactly to gen_random_uuid()'
);

SELECT ok(
  (
    SELECT regexp_replace(
      replace(lower(column_default), '::numeric', ''),
      '[()[:space:]'']',
      '',
      'g'
    ) IN ('1', '1.0', '1.00', '1.000', '1.0000')
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name = 'quantity_per_unit'
  ),
  'quantity_per_unit has the approved semantic numeric-one default under numeric(14,4)'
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
      AND table_name = 'inventory_usage_rules'
      AND column_name = 'formula_parameters'
  ),
  'formula_parameters defaults exactly to an empty jsonb object'
);

SELECT ok(
  (
    SELECT count(*) = 2
      AND bool_and(lower(column_default) = 'true')
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name IN ('is_active', 'is_provisional')
  ),
  'is_active and is_provisional default exactly to true'
);

SELECT ok(
  (
    SELECT count(*) = 2
      AND bool_and(
        replace(lower(column_default), 'pg_catalog.', '') = 'now()'
      )
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name IN ('created_at', 'updated_at')
  ),
  'created_at and updated_at default exactly to now()'
);

SELECT ok(
  (
    SELECT count(*) = 7
      AND bool_and(is_nullable = 'YES')
      AND bool_and(column_default IS NULL)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name IN (
        'paper_size',
        'coverage_tier_id',
        'photo_option_id',
        'photo_material',
        'finishing_code',
        'tarpaulin_material_id',
        'tarpaulin_addon_code'
      )
  ),
  'all seven selector columns are nullable and have no database default'
);

SELECT ok(
  (
    SELECT count(*) = 3
      AND bool_and(column_default IS NULL)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name IN (
        'service_code',
        'inventory_item_id',
        'consumption_basis'
      )
  ),
  'service_code, inventory_item_id, and consumption_basis have no database default'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_usage_rules'
      AND column_name IN (
        'selector_family',
        'priority',
        'approved_at',
        'approved_by',
        'promoted_at',
        'deactivated_at',
        'supersedes_rule_id',
        'notes',
        'metadata'
      )
  ),
  'inventory_usage_rules has no unapproved discriminator, priority, approval, promotion, lifecycle, supersession, note, or metadata column'
);
-- ============================================================
-- PRIMARY KEY, FOREIGN KEYS, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'inventory_usage_rules_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.inventory_usage_rules'::regclass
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

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.inventory_usage_rules'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'inventory_usage_rules has exactly one primary key'
);

CREATE TEMP VIEW inventory_usage_rules_fk_catalog AS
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
WHERE constraint_record.conrelid =
    'public.inventory_usage_rules'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_service_fkey'
      AND confrelid = 'public.services'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['service_code']::text[]
      AND parent_columns = ARRAY['code']::text[]
  ),
  'service foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_inventory_item_fkey'
      AND confrelid = 'public.inventory_items'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['inventory_item_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'inventory-item foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_coverage_tier_fkey'
      AND confrelid = 'public.coverage_tiers'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['coverage_tier_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'coverage-tier foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_photo_option_fkey'
      AND confrelid = 'public.photo_print_options'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['photo_option_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'photo-option foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_finishing_fkey'
      AND confrelid = 'public.finishing_options'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['finishing_code']::text[]
      AND parent_columns = ARRAY['code']::text[]
  ),
  'finishing foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_tarpaulin_material_fkey'
      AND confrelid = 'public.tarpaulin_materials'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['tarpaulin_material_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'tarpaulin-material foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_usage_rules_fk_catalog
    WHERE conname = 'inventory_usage_rules_tarpaulin_addon_fkey'
      AND confrelid = 'public.tarpaulin_addon_options'::regclass
      AND confdeltype = 'r'
      AND child_columns = ARRAY['tarpaulin_addon_code']::text[]
      AND parent_columns = ARRAY['code']::text[]
  ),
  'tarpaulin-add-on foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.inventory_usage_rules'::regclass
      AND contype = 'f'
  ),
  7::bigint,
  'inventory_usage_rules has exactly seven foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid = 'public.inventory_usage_rules'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'inventory_usage_rules has no separate table UNIQUE constraint'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid =
        'public.inventory_usage_rules'::regclass
      AND constraint_record.contype = 'c'
      AND constraint_record.conname =
        'inventory_usage_rules_quantity_per_unit_check'
      AND regexp_replace(
        replace(
          lower(
            pg_get_expr(
              constraint_record.conbin,
              constraint_record.conrelid
            )
          ),
          '::numeric',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) = 'quantity_per_unit>0'
  ),
  'quantity_per_unit has the approved positive-value CHECK constraint'
);

-- ============================================================
-- REQUIRED INDEX CONTRACTS
--
-- Future approved unrelated indexes remain allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid =
        'public.inventory_usage_rules'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_usage_rules_pkey'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = true
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'id'
      AND (index_record.indoption[0] & 1) = 0
      AND index_record.indpred IS NULL
  ),
  'primary-key index is exact, unique, ascending, valid, ready, live, and nonpartial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid =
        'public.inventory_usage_rules'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname =
        'inventory_usage_rules_active_selector_uidx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 12
      AND index_record.indnatts = 12
      AND pg_get_indexdef(index_record.indexrelid, 1, true) =
        'service_code'
      AND pg_get_indexdef(index_record.indexrelid, 2, true) =
        'inventory_item_id'
      AND regexp_replace(
        lower(pg_get_indexdef(index_record.indexrelid, 3, true)),
        '[()[:space:]]',
        '',
        'g'
      ) = 'paper_sizeisnull'
      AND regexp_replace(
        replace(
          lower(pg_get_indexdef(index_record.indexrelid, 4, true)),
          'public.',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) = 'coalescepaper_size,''short''::paper_size'
      AND regexp_replace(
        replace(
          lower(pg_get_indexdef(index_record.indexrelid, 5, true)),
          'pg_catalog.',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) =
        'coalescecoverage_tier_id,''00000000-0000-0000-0000-000000000000''::uuid'
      AND regexp_replace(
        replace(
          lower(pg_get_indexdef(index_record.indexrelid, 6, true)),
          'pg_catalog.',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) =
        'coalescephoto_option_id,''00000000-0000-0000-0000-000000000000''::uuid'
      AND regexp_replace(
        lower(pg_get_indexdef(index_record.indexrelid, 7, true)),
        '[()[:space:]]',
        '',
        'g'
      ) = 'photo_materialisnull'
      AND regexp_replace(
        replace(
          lower(pg_get_indexdef(index_record.indexrelid, 8, true)),
          'public.',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) = 'coalescephoto_material,''glossy''::photo_material'
      AND regexp_replace(
        lower(pg_get_indexdef(index_record.indexrelid, 9, true)),
        '[()[:space:]]',
        '',
        'g'
      ) IN (
        'coalescefinishing_code,''''',
        'coalescefinishing_code,''''::text'
      )
      AND regexp_replace(
        replace(
          lower(pg_get_indexdef(index_record.indexrelid, 10, true)),
          'pg_catalog.',
          ''
        ),
        '[()[:space:]]',
        '',
        'g'
      ) =
        'coalescetarpaulin_material_id,''00000000-0000-0000-0000-000000000000''::uuid'
      AND regexp_replace(
        lower(pg_get_indexdef(index_record.indexrelid, 11, true)),
        '[()[:space:]]',
        '',
        'g'
      ) IN (
        'coalescetarpaulin_addon_code,''''',
        'coalescetarpaulin_addon_code,''''::text'
      )
      AND pg_get_indexdef(index_record.indexrelid, 12, true) =
        'consumption_basis'
      AND (index_record.indoption[0] & 1) = 0
      AND (index_record.indoption[1] & 1) = 0
      AND (index_record.indoption[2] & 1) = 0
      AND (index_record.indoption[3] & 1) = 0
      AND (index_record.indoption[4] & 1) = 0
      AND (index_record.indoption[5] & 1) = 0
      AND (index_record.indoption[6] & 1) = 0
      AND (index_record.indoption[7] & 1) = 0
      AND (index_record.indoption[8] & 1) = 0
      AND (index_record.indoption[9] & 1) = 0
      AND (index_record.indoption[10] & 1) = 0
      AND (index_record.indoption[11] & 1) = 0
      AND regexp_replace(
        lower(
          pg_get_expr(
            index_record.indpred,
            index_record.indrelid
          )
        ),
        '[()[:space:]]',
        '',
        'g'
      ) IN ('is_active', 'is_active=true')
  ),
  'active selector index is the approved immutable null-normalized unique B-tree contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid =
        'public.inventory_usage_rules'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname =
        'inventory_usage_rules_service_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND index_record.indnatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) =
        'service_code'
      AND pg_get_indexdef(index_record.indexrelid, 2, true) =
        'is_active'
      AND (index_record.indoption[0] & 1) = 0
      AND (index_record.indoption[1] & 1) = 0
      AND index_record.indpred IS NULL
  ),
  'service lookup index is exact, nonunique, ascending, valid, ready, live, and nonpartial'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class
      ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method
      ON access_method.oid = index_class.relam
    WHERE index_record.indrelid =
        'public.inventory_usage_rules'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname =
        'inventory_usage_rules_item_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND index_record.indnatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) =
        'inventory_item_id'
      AND pg_get_indexdef(index_record.indexrelid, 2, true) =
        'is_active'
      AND (index_record.indoption[0] & 1) = 0
      AND (index_record.indoption[1] & 1) = 0
      AND index_record.indpred IS NULL
  ),
  'inventory-item lookup index is exact, nonunique, ascending, valid, ready, live, and nonpartial'
);

-- ============================================================
-- REQUIRED BASIC UPDATED_AT TRIGGER
--
-- Later approved validation and security triggers remain allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_usage_rules'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgname =
        'set_inventory_usage_rules_updated_at'
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
      AND trigger_record.tgtype = 19
      AND trigger_record.tgenabled = 'O'
  ),
  'inventory_usage_rules has the enabled row-level BEFORE UPDATE trigger using public.set_updated_at()'
);

-- ============================================================
-- DURABLE FIXTURE MODE
-- ============================================================

ALTER TABLE public.services DISABLE TRIGGER USER;
ALTER TABLE public.inventory_items DISABLE TRIGGER USER;
ALTER TABLE public.coverage_tiers DISABLE TRIGGER USER;
ALTER TABLE public.photo_print_options DISABLE TRIGGER USER;
ALTER TABLE public.finishing_options DISABLE TRIGGER USER;
ALTER TABLE public.tarpaulin_materials DISABLE TRIGGER USER;
ALTER TABLE public.tarpaulin_addon_options DISABLE TRIGGER USER;
ALTER TABLE public.inventory_usage_rules DISABLE TRIGGER USER;

ALTER TABLE public.inventory_usage_rules
  ENABLE TRIGGER set_inventory_usage_rules_updated_at;
-- ============================================================
-- CONFLICT-SAFE PARENT FIXTURES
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
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'standard',
    'queue_based'
  ),
  (
    'colored_print',
    'Colored Print',
    true,
    true,
    true,
    10,
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'standard',
    'queue_based'
  ),
  (
    'book_binding',
    'Book Binding',
    true,
    true,
    true,
    10,
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'standard',
    'queue_based'
  ),
  (
    'photo_print',
    'Photo Print',
    true,
    true,
    false,
    10,
    ARRAY['jpg'],
    ARRAY['image/jpeg'],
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
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'tarpaulin',
    'production_window'
  )
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.services
    WHERE code IN (
      'bw_print',
      'colored_print',
      'book_binding',
      'photo_print',
      'tarpaulin_printing'
    )
  ),
  5::bigint,
  'all five approved service parent rows are available'
);

INSERT INTO public.inventory_items (
  id,
  code,
  display_name,
  category,
  base_unit,
  reporting_unit,
  units_per_reporting_unit,
  default_minimum_threshold,
  is_active,
  is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000220101',
    'inventory_usage_item_022_main',
    'Inventory Usage Item 022 Main',
    'structural_test',
    'piece',
    NULL,
    1.0000,
    1.0000,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000220109',
    'inventory_usage_item_022_isolated',
    'Inventory Usage Item 022 Isolated',
    'structural_test',
    'unit',
    NULL,
    1.0000,
    0.0000,
    true,
    false
  )
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_items
    WHERE id IN (
      '00000000-0000-0000-0000-000000220101',
      '00000000-0000-0000-0000-000000220109'
    )
  ),
  2::bigint,
  'both isolated inventory-item parent rows are available'
);

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000220201',
  'colored_print',
  'inventory_usage_tier_022',
  'Inventory Usage Tier 022',
  'minimum_text',
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.coverage_tiers
    WHERE id = '00000000-0000-0000-0000-000000220201'
  ),
  1::bigint,
  'isolated coverage-tier parent row is available'
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  configuration,
  is_orderable,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000220301',
  'inventory_usage_photo_022',
  'loose_print',
  'Inventory Usage Photo 022',
  '{}'::jsonb,
  true,
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.photo_print_options
    WHERE id = '00000000-0000-0000-0000-000000220301'
  ),
  1::bigint,
  'isolated photo-option parent row is available'
);

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis,
  is_active
)
VALUES (
  'staple',
  'Staple',
  'per_copy',
  true
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.finishing_options
    WHERE code = 'staple'
  ),
  1::bigint,
  'approved finishing-option parent row is available'
);

INSERT INTO public.tarpaulin_materials (
  id,
  code,
  display_name,
  weight_oz,
  inventory_item_id,
  is_default,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000220401',
  'inventory_usage_material_022',
  'Inventory Usage Material 022',
  10.00,
  NULL,
  false,
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_materials
    WHERE id = '00000000-0000-0000-0000-000000220401'
  ),
  1::bigint,
  'isolated tarpaulin-material parent row is available'
);

INSERT INTO public.tarpaulin_addon_options (
  code,
  display_name,
  charging_basis,
  is_default,
  is_active,
  is_provisional
)
VALUES (
  'perimeter_eyelets',
  'Perimeter Eyelets',
  'per_eyelet',
  false,
  true,
  false
)
ON CONFLICT DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.tarpaulin_addon_options
    WHERE code = 'perimeter_eyelets'
  ),
  1::bigint,
  'approved tarpaulin-add-on parent row is available'
);

-- ============================================================
-- STRUCTURAL SELECTOR STORAGE
--
-- These rows exercise nullable selector columns and foreign keys.
-- They do not encode the deferred final selector-family truth
-- table or cross-table compatibility rules.
-- ============================================================

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  paper_size,
  coverage_tier_id,
  consumption_basis,
  quantity_per_unit,
  formula_parameters
)
VALUES (
  '00000000-0000-0000-0000-000000220501',
  'colored_print',
  '00000000-0000-0000-0000-000000220101',
  'a4',
  '00000000-0000-0000-0000-000000220201',
  'per_printed_page',
  1.2500,
  '{"fixture":"document"}'::jsonb
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  photo_option_id,
  photo_material,
  consumption_basis,
  quantity_per_unit,
  formula_parameters
)
VALUES (
  '00000000-0000-0000-0000-000000220502',
  'photo_print',
  '00000000-0000-0000-0000-000000220101',
  '00000000-0000-0000-0000-000000220301',
  'matte',
  'per_printed_piece',
  1.0000,
  '{"fixture":"photo"}'::jsonb
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  finishing_code,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220503',
  'bw_print',
  '00000000-0000-0000-0000-000000220101',
  'staple',
  'per_copy'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  tarpaulin_material_id,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220504',
  'tarpaulin_printing',
  '00000000-0000-0000-0000-000000220101',
  '00000000-0000-0000-0000-000000220401',
  'per_square_foot'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  tarpaulin_addon_code,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220505',
  'tarpaulin_printing',
  '00000000-0000-0000-0000-000000220101',
  'perimeter_eyelets',
  'per_eyelet'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  consumption_basis,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000220506',
  'book_binding',
  '00000000-0000-0000-0000-000000220109',
  'per_order',
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  consumption_basis,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000220507',
  'book_binding',
  '00000000-0000-0000-0000-000000220109',
  'per_order',
  false
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  paper_size,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220508',
  'book_binding',
  '00000000-0000-0000-0000-000000220109',
  'short',
  'per_order'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220509',
  'photo_print',
  '00000000-0000-0000-0000-000000220109',
  'per_selected_item'
);

INSERT INTO public.inventory_usage_rules (
  id,
  service_code,
  inventory_item_id,
  photo_material,
  consumption_basis
)
VALUES (
  '00000000-0000-0000-0000-000000220510',
  'photo_print',
  '00000000-0000-0000-0000-000000220109',
  'glossy',
  'per_selected_item'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_usage_rules
    WHERE id IN (
      '00000000-0000-0000-0000-000000220501',
      '00000000-0000-0000-0000-000000220502',
      '00000000-0000-0000-0000-000000220503',
      '00000000-0000-0000-0000-000000220504',
      '00000000-0000-0000-0000-000000220505',
      '00000000-0000-0000-0000-000000220506',
      '00000000-0000-0000-0000-000000220507',
      '00000000-0000-0000-0000-000000220508',
      '00000000-0000-0000-0000-000000220509',
      '00000000-0000-0000-0000-000000220510'
    )
  ),
  10::bigint,
  'all isolated structural usage-rule fixtures are stored'
);

SELECT ok(
  (
    SELECT paper_size = 'a4'
      AND coverage_tier_id =
        '00000000-0000-0000-0000-000000220201'
      AND photo_option_id IS NULL
      AND photo_material IS NULL
      AND finishing_code IS NULL
      AND tarpaulin_material_id IS NULL
      AND tarpaulin_addon_code IS NULL
      AND quantity_per_unit = 1.2500
      AND formula_parameters = '{"fixture":"document"}'::jsonb
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220501'
  ),
  'document selector columns and configuration values are stored structurally'
);

SELECT ok(
  (
    SELECT photo_option_id =
        '00000000-0000-0000-0000-000000220301'
      AND photo_material = 'matte'
      AND paper_size IS NULL
      AND coverage_tier_id IS NULL
      AND finishing_code IS NULL
      AND tarpaulin_material_id IS NULL
      AND tarpaulin_addon_code IS NULL
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220502'
  ),
  'photo selector columns are stored structurally'
);

SELECT ok(
  (
    SELECT finishing_code = 'staple'
      AND paper_size IS NULL
      AND coverage_tier_id IS NULL
      AND photo_option_id IS NULL
      AND photo_material IS NULL
      AND tarpaulin_material_id IS NULL
      AND tarpaulin_addon_code IS NULL
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220503'
  ),
  'finishing selector column is stored structurally'
);

SELECT ok(
  (
    SELECT tarpaulin_material_id =
        '00000000-0000-0000-0000-000000220401'
      AND tarpaulin_addon_code IS NULL
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220504'
  ),
  'tarpaulin material selector is stored structurally'
);

SELECT ok(
  (
    SELECT tarpaulin_material_id IS NULL
      AND tarpaulin_addon_code = 'perimeter_eyelets'
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220505'
  ),
  'tarpaulin add-on selector is stored structurally'
);

SELECT ok(
  (
    SELECT quantity_per_unit = 1.0000
      AND formula_parameters = '{}'::jsonb
      AND is_active = true
      AND is_provisional = true
      AND created_at = '2000-01-01 00:00:00+00'::timestamptz
      AND updated_at = '2000-01-01 00:00:00+00'::timestamptz
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220506'
  ),
  'base rule uses the approved quantity, JSONB, active, and provisional defaults'
);

SELECT ok(
  (
    SELECT is_active = false
      AND quantity_per_unit = 1.0000
      AND formula_parameters = '{}'::jsonb
      AND is_provisional = true
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220507'
  ),
  'an otherwise identical inactive selector row is accepted'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_usage_rules
    WHERE service_code = 'book_binding'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000220109'
      AND consumption_basis = 'per_order'
      AND is_active = true
      AND (
        paper_size IS NULL
        OR paper_size = 'short'
      )
  ),
  2::bigint,
  'paper_size NULL and paper_size short remain distinct active selector identities'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_usage_rules
    WHERE service_code = 'photo_print'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000220109'
      AND consumption_basis = 'per_selected_item'
      AND is_active = true
      AND (
        photo_material IS NULL
        OR photo_material = 'glossy'
      )
  ),
  2::bigint,
  'photo_material NULL and photo_material glossy remain distinct active selector identities'
);

SELECT is(
  (
    SELECT updated_at
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220506'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'timestamp fixture initially preserves its explicit updated_at value'
);

UPDATE public.inventory_usage_rules
SET updated_at = '1999-01-01 00:00:00+00'
WHERE id = '00000000-0000-0000-0000-000000220506';

SELECT ok(
  (
    SELECT service_code = 'book_binding'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000220109'
      AND paper_size IS NULL
      AND coverage_tier_id IS NULL
      AND photo_option_id IS NULL
      AND photo_material IS NULL
      AND finishing_code IS NULL
      AND tarpaulin_material_id IS NULL
      AND tarpaulin_addon_code IS NULL
      AND consumption_basis = 'per_order'
      AND quantity_per_unit = 1.0000
      AND formula_parameters = '{}'::jsonb
      AND is_active = true
      AND is_provisional = true
      AND created_at = '2000-01-01 00:00:00+00'::timestamptz
      AND updated_at > '2000-01-01 00:00:00+00'::timestamptz
    FROM public.inventory_usage_rules
    WHERE id = '00000000-0000-0000-0000-000000220506'
  ),
  'updated_at trigger advances the timestamp without changing business fields'
);
-- ============================================================
-- REQUIRED NOT-NULL, CHECK, FOREIGN-KEY, AND UNIQUENESS BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      NULL,
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package'
    )
  $$,
  '23502',
  NULL::text,
  'id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000220109',
      'per_package'
    )
  $$,
  '23502',
  NULL::text,
  'service_code rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'book_binding',
      NULL,
      'per_package'
    )
  $$,
  '23502',
  NULL::text,
  'inventory_item_id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'consumption_basis rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      quantity_per_unit
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'quantity_per_unit rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      formula_parameters
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'formula_parameters rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      is_active
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'is_active rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      is_provisional
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'is_provisional rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      created_at
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'created_at rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      updated_at
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'updated_at rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      quantity_per_unit
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      0.0000
    )
  $$,
  '23514',
  NULL::text,
  'quantity_per_unit rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      quantity_per_unit
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_package',
      -0.0001
    )
  $$,
  '23514',
  NULL::text,
  'quantity_per_unit rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'unknown_service_022',
      '00000000-0000-0000-0000-000000220101',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown service is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000229901',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown inventory item is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      coverage_tier_id,
      consumption_basis
    )
    VALUES (
      'colored_print',
      '00000000-0000-0000-0000-000000220101',
      '00000000-0000-0000-0000-000000229902',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown coverage tier is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      photo_option_id,
      consumption_basis
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000220101',
      '00000000-0000-0000-0000-000000229903',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown photo option is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      finishing_code,
      consumption_basis
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000220101',
      'unknown_finishing_022',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown finishing option is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_material_id,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000220101',
      '00000000-0000-0000-0000-000000229904',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown tarpaulin material is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_addon_code,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000220101',
      'unknown_addon_022',
      'per_package'
    )
  $$,
  '23503',
  NULL::text,
  'unknown tarpaulin add-on is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis,
      quantity_per_unit,
      formula_parameters,
      is_active,
      is_provisional
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000220109',
      'per_order',
      9.0000,
      '{"duplicate":true}'::jsonb,
      true,
      false
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active selector is rejected even when non-selector configuration differs'
);

-- ============================================================
-- RUNTIME ON DELETE RESTRICT BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.services
    WHERE code = 'book_binding'
  $$,
  '23503',
  NULL::text,
  'referenced service cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.inventory_items
    WHERE id = '00000000-0000-0000-0000-000000220109'
  $$,
  '23503',
  NULL::text,
  'referenced inventory item cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.coverage_tiers
    WHERE id = '00000000-0000-0000-0000-000000220201'
  $$,
  '23503',
  NULL::text,
  'referenced coverage tier cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.photo_print_options
    WHERE id = '00000000-0000-0000-0000-000000220301'
  $$,
  '23503',
  NULL::text,
  'referenced photo option cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.finishing_options
    WHERE code = 'staple'
  $$,
  '23503',
  NULL::text,
  'referenced finishing option cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_materials
    WHERE id = '00000000-0000-0000-0000-000000220401'
  $$,
  '23503',
  NULL::text,
  'referenced tarpaulin material cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_addon_options
    WHERE code = 'perimeter_eyelets'
  $$,
  '23503',
  NULL::text,
  'referenced tarpaulin add-on cannot be deleted'
);

SELECT * FROM finish();

ROLLBACK;
