BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.branch_inventory') IS NOT NULL,
  'branch_inventory table exists'
);

SELECT ok(
  to_regclass('public.branches') IS NOT NULL,
  'branches dependency exists'
);

SELECT ok(
  to_regclass('public.inventory_items') IS NOT NULL,
  'inventory_items dependency exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at dependency exists'
);

-- ============================================================
-- EXACT SIX-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_branch_inventory_columns (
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

INSERT INTO expected_branch_inventory_columns (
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
  (
    1,
    'branch_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    2,
    'inventory_item_id',
    'pg_catalog',
    'uuid',
    'NO',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    3,
    'quantity_on_hand',
    'pg_catalog',
    'numeric',
    'NO',
    true,
    14,
    4,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    4,
    'minimum_threshold',
    'pg_catalog',
    'numeric',
    'NO',
    false,
    14,
    4,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    5,
    'created_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    6,
    'updated_at',
    'pg_catalog',
    'timestamptz',
    'NO',
    true,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branch_inventory'
  ),
  6::bigint,
  'branch_inventory has exactly six columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branch_inventory'
  ),
  ARRAY[
    'branch_id',
    'inventory_item_id',
    'quantity_on_hand',
    'minimum_threshold',
    'created_at',
    'updated_at'
  ]::text[],
  'branch_inventory has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_branch_inventory_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'branch_inventory'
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
      AND actual.numeric_precision
        IS NOT DISTINCT FROM
          expected.numeric_precision
      AND actual.numeric_scale
        IS NOT DISTINCT FROM
          expected.numeric_scale
      AND actual.is_identity =
        expected.is_identity
      AND actual.identity_generation
        IS NOT DISTINCT FROM
          expected.identity_generation
      AND actual.is_generated =
        expected.is_generated
  ),
  6::bigint,
  'all columns match the approved type, precision, scale, nullability, default-presence, identity, and generation contract'
);

SELECT ok(
  (
    SELECT regexp_replace(
      replace(
        lower(column_default),
        '::numeric',
        ''
      ),
      '[()[:space:]'']',
      '',
      'g'
    ) IN (
      '0',
      '0.0',
      '0.00',
      '0.000',
      '0.0000'
    )
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branch_inventory'
      AND column_name = 'quantity_on_hand'
  ),
  'quantity_on_hand has the approved semantic numeric-zero default under numeric(14,4)'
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
      AND table_name = 'branch_inventory'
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
      AND table_name = 'branch_inventory'
      AND column_name = 'updated_at'
  ),
  'updated_at defaults exactly to now()'
);

SELECT ok(
  (
    SELECT count(*) = 3
      AND bool_and(column_default IS NULL)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branch_inventory'
      AND column_name IN (
        'branch_id',
        'inventory_item_id',
        'minimum_threshold'
      )
  ),
  'branch_id, inventory_item_id, and minimum_threshold have no database defaults'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branch_inventory'
      AND column_name IN (
        'id',
        'reserved_quantity',
        'available_quantity',
        'maximum_quantity',
        'incoming_quantity',
        'damaged_quantity',
        'is_active',
        'deleted_at',
        'deactivated_at',
        'last_transaction_id',
        'metadata'
      )
  ),
  'branch_inventory has no unapproved surrogate, reservation, availability, maximum, incoming, damaged, lifecycle, audit-link, or metadata column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEY, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'branch_inventory_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid =
        'public.branch_inventory'::regclass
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
        'branch_id',
        'inventory_item_id'
      ]::text[]
  ),
  'primary key is exactly branch_id and inventory_item_id in approved order'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.branch_inventory'::regclass
      AND contype = 'p'
  ),
  1::bigint,
  'branch_inventory has exactly one primary key'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'branch_inventory_branch_fkey'
      AND constraint_record.contype = 'f'
      AND constraint_record.conrelid =
        'public.branch_inventory'::regclass
      AND constraint_record.confrelid =
        'public.branches'::regclass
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
      ) = ARRAY['branch_id']::text[]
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
  'branch foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname =
        'branch_inventory_inventory_item_fkey'
      AND constraint_record.contype = 'f'
      AND constraint_record.conrelid =
        'public.branch_inventory'::regclass
      AND constraint_record.confrelid =
        'public.inventory_items'::regclass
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
      ) = ARRAY['inventory_item_id']::text[]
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
  'inventory-item foreign key is exact and uses ON DELETE RESTRICT'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.branch_inventory'::regclass
      AND contype = 'f'
  ),
  2::bigint,
  'branch_inventory has exactly two foreign keys'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_constraint
    WHERE conrelid =
        'public.branch_inventory'::regclass
      AND contype = 'u'
  ),
  0::bigint,
  'branch_inventory has no separate UNIQUE constraint'
);

SELECT is(
  (
    SELECT array_agg(
      constraint_record.conname || ':' ||
      regexp_replace(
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
      )
      ORDER BY constraint_record.conname
    )::text[]
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid =
        'public.branch_inventory'::regclass
      AND constraint_record.contype = 'c'
  ),
  ARRAY[
    'branch_inventory_minimum_threshold_check:minimum_threshold>=0',
    'branch_inventory_quantity_on_hand_check:quantity_on_hand>=0'
  ]::text[],
  'CHECK constraints are exactly the two approved nonnegative rules with approved names'
);

-- ============================================================
-- REQUIRED INDEX CONTRACTS
--
-- Future approved unrelated and security-supporting indexes
-- remain allowed.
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
        'public.branch_inventory'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'branch_inventory_pkey'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = true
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
      ) = 'inventory_item_id'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND (
        index_record.indoption[1] & 1
      ) = 0
      AND index_record.indpred IS NULL
  ),
  'composite primary-key index is exact, unique, ascending, valid, ready, live, nonpartial, and has no included columns'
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
        'public.branch_inventory'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'branch_inventory_branch_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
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
      ) = 'branch_id'
      AND (
        index_record.indoption[0] & 1
      ) = 0
      AND index_record.indpred IS NULL
  ),
  'branch lookup index is exact, nonunique, ascending, valid, ready, live, nonpartial, and has no included columns'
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
        'public.branch_inventory'::regclass
      AND index_class.relnamespace =
        'public'::regnamespace
      AND index_class.relname =
        'branch_inventory_low_stock_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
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
      ) = 'branch_id'
      AND (
        index_record.indoption[0] & 1
      ) = 0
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
      ) = 'quantity_on_hand<=minimum_threshold'
  ),
  'low-stock index is exact, nonunique, ascending, valid, ready, live, partial on the approved predicate, and has no included columns'
);

-- ============================================================
-- REQUIRED BASIC UPDATED_AT TRIGGER
--
-- Later approved inventory and security triggers remain allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.branch_inventory'::regclass
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgname =
        'set_branch_inventory_updated_at'
      AND trigger_record.tgfoid =
        'public.set_updated_at()'::regprocedure
      AND trigger_record.tgtype = 19
      AND trigger_record.tgenabled = 'O'
  ),
  'branch_inventory has the enabled row-level BEFORE UPDATE trigger using public.set_updated_at()'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- Future parent initialization triggers and future target-table
-- workflow/security triggers are disabled only inside this
-- rolled-back transaction. The required target timestamp
-- trigger is re-enabled for its isolated behavioral test.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.inventory_items
  DISABLE TRIGGER USER;

ALTER TABLE public.branch_inventory
  DISABLE TRIGGER USER;

ALTER TABLE public.branch_inventory
  ENABLE TRIGGER set_branch_inventory_updated_at;

-- ============================================================
-- CONFLICT-SAFE BRANCH FIXTURES
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000210001',
    'Branch Inventory Main Branch 021',
    'Branch Inventory Main Address 021',
    true
  ),
  (
    '00000000-0000-0000-0000-000000210009',
    'Branch Inventory Isolated Branch 021',
    'Branch Inventory Isolated Address 021',
    true
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.branches
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000210001'
        AND name =
          'Branch Inventory Main Branch 021'
        AND address =
          'Branch Inventory Main Address 021'
        AND is_active = true
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000210009'
        AND name =
          'Branch Inventory Isolated Branch 021'
        AND address =
          'Branch Inventory Isolated Address 021'
        AND is_active = true
      )
  ),
  2::bigint,
  'branch prerequisites match their exact isolated contracts'
);

-- ============================================================
-- CONFLICT-SAFE INVENTORY-ITEM FIXTURES
-- ============================================================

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
    '00000000-0000-0000-0000-000000210101',
    'branch_inventory_item_021_a',
    'Branch Inventory Item 021 A',
    'structural_test',
    'piece',
    NULL,
    1.0000,
    2.0000,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000210102',
    'branch_inventory_item_021_b',
    'Branch Inventory Item 021 B',
    'structural_test',
    'sheet',
    'ream',
    500.0000,
    5.0000,
    true,
    false
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_items
    WHERE
      (
        id =
          '00000000-0000-0000-0000-000000210101'
        AND code =
          'branch_inventory_item_021_a'
        AND display_name =
          'Branch Inventory Item 021 A'
        AND category = 'structural_test'
        AND base_unit = 'piece'
        AND reporting_unit IS NULL
        AND units_per_reporting_unit = 1.0000
        AND default_minimum_threshold = 2.0000
        AND is_active = true
        AND is_provisional = false
      )
      OR
      (
        id =
          '00000000-0000-0000-0000-000000210102'
        AND code =
          'branch_inventory_item_021_b'
        AND display_name =
          'Branch Inventory Item 021 B'
        AND category = 'structural_test'
        AND base_unit = 'sheet'
        AND reporting_unit = 'ream'
        AND units_per_reporting_unit = 500.0000
        AND default_minimum_threshold = 5.0000
        AND is_active = true
        AND is_provisional = false
      )
  ),
  2::bigint,
  'inventory-item prerequisites match their exact isolated contracts'
);

-- ============================================================
-- VALID BRANCH-INVENTORY ROWS
-- ============================================================

INSERT INTO public.branch_inventory (
  branch_id,
  inventory_item_id,
  minimum_threshold,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000210001',
  '00000000-0000-0000-0000-000000210101',
  0.0000,
  '2000-01-01 00:00:00+00',
  '2000-01-01 00:00:00+00'
);

INSERT INTO public.branch_inventory (
  branch_id,
  inventory_item_id,
  quantity_on_hand,
  minimum_threshold
)
VALUES (
  '00000000-0000-0000-0000-000000210001',
  '00000000-0000-0000-0000-000000210102',
  12.3456,
  5.0000
);

INSERT INTO public.branch_inventory (
  branch_id,
  inventory_item_id,
  quantity_on_hand,
  minimum_threshold
)
VALUES (
  '00000000-0000-0000-0000-000000210009',
  '00000000-0000-0000-0000-000000210101',
  2.0000,
  3.0000
);

SELECT ok(
  (
    SELECT quantity_on_hand = 0.0000
      AND minimum_threshold = 0.0000
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  'default zero quantity and an explicit zero threshold are accepted'
);

SELECT ok(
  (
    SELECT quantity_on_hand = 12.3456
      AND minimum_threshold = 5.0000
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210102'
  ),
  'positive quantity and threshold preserve numeric scale-four values'
);

SELECT ok(
  (
    SELECT quantity_on_hand <= minimum_threshold
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210009'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  'low-stock state is represented by quantity_on_hand less than or equal to minimum_threshold'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id =
      '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id IN (
        '00000000-0000-0000-0000-000000210101',
        '00000000-0000-0000-0000-000000210102'
      )
  ),
  2::bigint,
  'one branch can store balances for multiple inventory items'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
      '00000000-0000-0000-0000-000000210101'
      AND branch_id IN (
        '00000000-0000-0000-0000-000000210001',
        '00000000-0000-0000-0000-000000210009'
      )
  ),
  2::bigint,
  'the same inventory item can have independent balances at multiple branches'
);

SELECT ok(
  (
    SELECT created_at IS NOT NULL
      AND updated_at IS NOT NULL
      AND updated_at >= created_at
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210102'
  ),
  'database timestamp defaults populate a valid initial timestamp pair'
);

-- ============================================================
-- ISOLATED UPDATED_AT BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT updated_at
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'timestamp fixture initially preserves its explicit updated_at value'
);

UPDATE public.branch_inventory
SET updated_at =
  '1999-01-01 00:00:00+00'
WHERE branch_id =
    '00000000-0000-0000-0000-000000210001'
  AND inventory_item_id =
    '00000000-0000-0000-0000-000000210101';

SELECT ok(
  (
    SELECT updated_at >
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  'updated_at trigger overrides a caller-supplied stale timestamp'
);

SELECT is(
  (
    SELECT created_at
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  '2000-01-01 00:00:00+00'::timestamptz,
  'updated_at-only behavior preserves created_at'
);

SELECT ok(
  (
    SELECT branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
      AND quantity_on_hand = 0.0000
      AND minimum_threshold = 0.0000
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000210001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000210101'
  ),
  'updated_at-only behavior preserves every business field'
);

-- ============================================================
-- REQUIRED-COLUMN NULL REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000210101',
      1.0000
    )
  $$,
  '23502',
  NULL::text,
  'branch_id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      NULL,
      1.0000
    )
  $$,
  '23502',
  NULL::text,
  'inventory_item_id rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      quantity_on_hand,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      NULL,
      1.0000
    )
  $$,
  '23502',
  NULL::text,
  'quantity_on_hand rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'minimum_threshold rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      1.0000,
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'created_at rejects explicit null'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold,
      updated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      1.0000,
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'updated_at rejects explicit null'
);

-- ============================================================
-- CHECK-CONSTRAINT REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      quantity_on_hand,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      -0.0001,
      1.0000
    )
  $$,
  '23514',
  NULL::text,
  'quantity_on_hand rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      quantity_on_hand,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210102',
      1.0000,
      -0.0001
    )
  $$,
  '23514',
  NULL::text,
  'minimum_threshold rejects negative values'
);

-- ============================================================
-- FOREIGN-KEY AND COMPOSITE-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000219901',
      '00000000-0000-0000-0000-000000210101',
      1.0000
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000219902',
      1.0000
    )
  $$,
  '23503',
  NULL::text,
  'unknown inventory item is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branch_inventory (
      branch_id,
      inventory_item_id,
      minimum_threshold
    )
    VALUES (
      '00000000-0000-0000-0000-000000210001',
      '00000000-0000-0000-0000-000000210101',
      9.0000
    )
  $$,
  '23505',
  NULL::text,
  'duplicate branch and inventory-item pair is rejected'
);

-- ============================================================
-- PARENT DELETE RESTRICTIONS
--
-- Each isolated parent is referenced by branch_inventory and by
-- no other test fixture, so the observed failure exercises the
-- intended foreign key directly.
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000210009'
  $$,
  '23503',
  NULL::text,
  'referenced branch deletion is restricted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.inventory_items
    WHERE id =
      '00000000-0000-0000-0000-000000210102'
  $$,
  '23503',
  NULL::text,
  'referenced inventory-item deletion is restricted'
);

SELECT * FROM finish();

ROLLBACK;
