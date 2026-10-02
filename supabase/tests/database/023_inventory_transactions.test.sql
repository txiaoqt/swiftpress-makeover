BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT AND DIRECT-DEPENDENCY EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.inventory_transactions') IS NOT NULL,
  'inventory_transactions table exists'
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
  to_regclass('public.orders') IS NOT NULL,
  'orders dependency exists'
);

SELECT ok(
  to_regclass('public.release_records') IS NOT NULL,
  'release_records dependency exists'
);

SELECT ok(
  to_regclass('public.profiles') IS NOT NULL,
  'profiles dependency exists'
);

SELECT ok(
  to_regtype('public.inventory_transaction_type') IS NOT NULL,
  'inventory_transaction_type enum exists'
);

-- ============================================================
-- EXACT ENUM CONTRACT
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
      AND type_record.typname = 'inventory_transaction_type'
  ),
  ARRAY[
    'automatic_deduction',
    'manual_restock',
    'manual_adjustment',
    'system_adjustment'
  ]::text[],
  'inventory_transaction_type contains exactly the approved labels in approved order'
);

-- ============================================================
-- EXACT FOURTEEN-COLUMN CONTRACT
-- ============================================================

CREATE TEMP TABLE expected_inventory_transaction_columns (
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

INSERT INTO expected_inventory_transaction_columns (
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
    'id',
    'pg_catalog',
    'int8',
    'NO',
    false,
    64,
    0,
    'YES',
    'ALWAYS',
    'NEVER'
  ),
  (
    2,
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
    3,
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
    4,
    'order_id',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    5,
    'release_record_id',
    'pg_catalog',
    'int8',
    'YES',
    false,
    64,
    0,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    6,
    'transaction_type',
    'public',
    'inventory_transaction_type',
    'NO',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    7,
    'quantity_delta',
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
    8,
    'quantity_before',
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
    9,
    'quantity_after',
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
    10,
    'performed_by',
    'pg_catalog',
    'uuid',
    'YES',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    11,
    'idempotency_key',
    'pg_catalog',
    'text',
    'NO',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    12,
    'reason',
    'pg_catalog',
    'text',
    'YES',
    false,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    13,
    'metadata',
    'pg_catalog',
    'jsonb',
    'NO',
    true,
    NULL,
    NULL,
    'NO',
    NULL,
    'NEVER'
  ),
  (
    14,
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
  );

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_transactions'
  ),
  14::bigint,
  'inventory_transactions has exactly fourteen columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_name
      ORDER BY ordinal_position
    )::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_transactions'
  ),
  ARRAY[
    'id',
    'branch_id',
    'inventory_item_id',
    'order_id',
    'release_record_id',
    'transaction_type',
    'quantity_delta',
    'quantity_before',
    'quantity_after',
    'performed_by',
    'idempotency_key',
    'reason',
    'metadata',
    'created_at'
  ]::text[],
  'inventory_transactions has the exact approved column order'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_inventory_transaction_columns AS expected
    JOIN information_schema.columns AS actual
      ON actual.table_schema = 'public'
      AND actual.table_name = 'inventory_transactions'
      AND actual.ordinal_position = expected.ordinal_position
      AND actual.column_name = expected.column_name
    WHERE actual.udt_schema = expected.udt_schema
      AND actual.udt_name = expected.udt_name
      AND actual.is_nullable = expected.is_nullable
      AND (actual.column_default IS NOT NULL) = expected.has_default
      AND actual.numeric_precision IS NOT DISTINCT FROM expected.numeric_precision
      AND actual.numeric_scale IS NOT DISTINCT FROM expected.numeric_scale
      AND actual.is_identity = expected.is_identity
      AND actual.identity_generation IS NOT DISTINCT FROM expected.identity_generation
      AND actual.is_generated = expected.is_generated
  ),
  14::bigint,
  'all columns match the approved type, precision, scale, nullability, default-presence, identity, and generation contract'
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
      AND table_name = 'inventory_transactions'
      AND column_name = 'id'
  ),
  'id is bigint GENERATED ALWAYS AS IDENTITY without an ordinary default'
);

SELECT ok(
  pg_get_serial_sequence('public.inventory_transactions', 'id') IS NOT NULL,
  'identity backing sequence exists without freezing its generated name or settings'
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
      AND table_name = 'inventory_transactions'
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
      AND table_name = 'inventory_transactions'
      AND column_name = 'created_at'
  ),
  'created_at defaults exactly to now()'
);

SELECT is(
  (
    SELECT array_agg(column_name ORDER BY ordinal_position)::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_transactions'
      AND is_nullable = 'YES'
  ),
  ARRAY['order_id', 'release_record_id', 'performed_by', 'reason']::text[],
  'only the four approved optional columns are nullable'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'inventory_transactions'
      AND column_name IN (
        'updated_at',
        'branch_inventory_id',
        'inventory_usage_rule_id',
        'approved_by',
        'deleted_at',
        'is_active',
        'status',
        'balance_snapshot',
        'unit_cost',
        'total_cost'
      )
  ),
  'inventory_transactions has no unapproved mutable, soft-delete, workflow-link, status, or cost column'
);

-- ============================================================
-- PRIMARY KEY, FOREIGN KEY, UNIQUE, AND CHECK CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'inventory_transactions_pkey'
      AND constraint_record.contype = 'p'
      AND constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(constraint_record.conkey) WITH ORDINALITY AS key_record(attnum, key_order)
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid = constraint_record.conrelid
          AND attribute_record.attnum = key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['id']::text[]
  ),
  'primary key is exactly id with the approved name'
);

SELECT is(
  (SELECT count(*) FROM pg_constraint
   WHERE conrelid = 'public.inventory_transactions'::regclass
     AND contype = 'p'),
  1::bigint,
  'inventory_transactions has exactly one primary key'
);

CREATE TEMP VIEW inventory_transactions_fk_catalog AS
SELECT
  constraint_record.conname,
  constraint_record.confrelid,
  constraint_record.confdeltype,
  constraint_record.confupdtype,
  ARRAY(
    SELECT child_attribute.attname::text
    FROM unnest(constraint_record.conkey) WITH ORDINALITY AS child_key(attnum, key_order)
    JOIN pg_attribute AS child_attribute
      ON child_attribute.attrelid = constraint_record.conrelid
      AND child_attribute.attnum = child_key.attnum
    ORDER BY child_key.key_order
  ) AS child_columns,
  ARRAY(
    SELECT parent_attribute.attname::text
    FROM unnest(constraint_record.confkey) WITH ORDINALITY AS parent_key(attnum, key_order)
    JOIN pg_attribute AS parent_attribute
      ON parent_attribute.attrelid = constraint_record.confrelid
      AND parent_attribute.attnum = parent_key.attnum
    ORDER BY parent_key.key_order
  ) AS parent_columns
FROM pg_constraint AS constraint_record
WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
  AND constraint_record.contype = 'f';

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_transactions_fk_catalog
    WHERE conname = 'inventory_transactions_branch_fkey'
      AND confrelid = 'public.branches'::regclass
      AND confdeltype = 'r'
      AND confupdtype = 'a'
      AND child_columns = ARRAY['branch_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'branch_id foreign key is exact, uses ON DELETE RESTRICT, and keeps default ON UPDATE NO ACTION'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_transactions_fk_catalog
    WHERE conname = 'inventory_transactions_inventory_item_fkey'
      AND confrelid = 'public.inventory_items'::regclass
      AND confdeltype = 'r'
      AND confupdtype = 'a'
      AND child_columns = ARRAY['inventory_item_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'inventory_item_id foreign key is exact, uses ON DELETE RESTRICT, and keeps default ON UPDATE NO ACTION'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_transactions_fk_catalog
    WHERE conname = 'inventory_transactions_order_fkey'
      AND confrelid = 'public.orders'::regclass
      AND confdeltype = 'r'
      AND confupdtype = 'a'
      AND child_columns = ARRAY['order_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'order_id foreign key is exact, uses ON DELETE RESTRICT, and keeps default ON UPDATE NO ACTION'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_transactions_fk_catalog
    WHERE conname = 'inventory_transactions_release_record_fkey'
      AND confrelid = 'public.release_records'::regclass
      AND confdeltype = 'r'
      AND confupdtype = 'a'
      AND child_columns = ARRAY['release_record_id']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'release_record_id foreign key is exact, uses ON DELETE RESTRICT, and keeps default ON UPDATE NO ACTION'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM inventory_transactions_fk_catalog
    WHERE conname = 'inventory_transactions_performed_by_fkey'
      AND confrelid = 'public.profiles'::regclass
      AND confdeltype = 'r'
      AND confupdtype = 'a'
      AND child_columns = ARRAY['performed_by']::text[]
      AND parent_columns = ARRAY['id']::text[]
  ),
  'performed_by foreign key is exact, uses ON DELETE RESTRICT, and keeps default ON UPDATE NO ACTION'
);

SELECT is(
  (SELECT count(*) FROM inventory_transactions_fk_catalog),
  5::bigint,
  'inventory_transactions has exactly five foreign keys'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conname = 'inventory_transactions_idempotency_key_key'
      AND constraint_record.contype = 'u'
      AND constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND ARRAY(
        SELECT attribute_record.attname::text
        FROM unnest(constraint_record.conkey) WITH ORDINALITY AS key_record(attnum, key_order)
        JOIN pg_attribute AS attribute_record
          ON attribute_record.attrelid = constraint_record.conrelid
          AND attribute_record.attnum = key_record.attnum
        ORDER BY key_record.key_order
      ) = ARRAY['idempotency_key']::text[]
  ),
  'global UNIQUE constraint is exactly idempotency_key with the approved name'
);

SELECT is(
  (SELECT count(*) FROM pg_constraint
   WHERE conrelid = 'public.inventory_transactions'::regclass
     AND contype = 'u'),
  1::bigint,
  'inventory_transactions has exactly one separate UNIQUE constraint'
);

SELECT is(
  (SELECT count(*) FROM pg_constraint
   WHERE conrelid = 'public.inventory_transactions'::regclass
     AND contype = 'c'),
  5::bigint,
  'inventory_transactions has exactly the five approved row-local CHECK constraints'
);

SELECT is(
  (
    SELECT regexp_replace(
      replace(
        lower(pg_get_expr(constraint_record.conbin, constraint_record.conrelid)),
        '::numeric',
        ''
      ),
      '[()[:space:]]',
      '',
      'g'
    )
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND constraint_record.conname = 'inventory_transactions_quantity_delta_check'
      AND constraint_record.contype = 'c'
  ),
  'quantity_delta<>0',
  'inventory_transactions_quantity_delta_check has the exact approved expression'
);

SELECT is(
  (
    SELECT regexp_replace(
      replace(
        lower(pg_get_expr(constraint_record.conbin, constraint_record.conrelid)),
        '::numeric',
        ''
      ),
      '[()[:space:]]',
      '',
      'g'
    )
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND constraint_record.conname = 'inventory_transactions_quantity_before_check'
      AND constraint_record.contype = 'c'
  ),
  'quantity_before>=0',
  'inventory_transactions_quantity_before_check has the exact approved expression'
);

SELECT is(
  (
    SELECT regexp_replace(
      replace(
        lower(pg_get_expr(constraint_record.conbin, constraint_record.conrelid)),
        '::numeric',
        ''
      ),
      '[()[:space:]]',
      '',
      'g'
    )
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND constraint_record.conname = 'inventory_transactions_quantity_after_check'
      AND constraint_record.contype = 'c'
  ),
  'quantity_after>=0',
  'inventory_transactions_quantity_after_check has the exact approved expression'
);

SELECT is(
  (
    SELECT regexp_replace(
      replace(
        lower(pg_get_expr(constraint_record.conbin, constraint_record.conrelid)),
        '::numeric',
        ''
      ),
      '[()[:space:]]',
      '',
      'g'
    )
    FROM pg_constraint AS constraint_record
    WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND constraint_record.conname = 'inventory_transactions_quantity_balance_check'
      AND constraint_record.contype = 'c'
  ),
  'quantity_after=quantity_before+quantity_delta',
  'inventory_transactions_quantity_balance_check has the exact approved expression'
);

SELECT is(
  (
    SELECT array_agg(attribute_record.attname::text ORDER BY attribute_record.attname)::text[]
    FROM pg_constraint AS constraint_record
    CROSS JOIN LATERAL unnest(constraint_record.conkey) AS key_record(attnum)
    JOIN pg_attribute AS attribute_record
      ON attribute_record.attrelid = constraint_record.conrelid
      AND attribute_record.attnum = key_record.attnum
    WHERE constraint_record.conrelid = 'public.inventory_transactions'::regclass
      AND constraint_record.conname = 'inventory_transactions_type_rules_check'
      AND constraint_record.contype = 'c'
  ),
  ARRAY[
    'metadata',
    'order_id',
    'performed_by',
    'quantity_delta',
    'reason',
    'release_record_id',
    'transaction_type'
  ]::text[],
  'transaction-type CHECK references exactly the approved row-local rule columns'
);
-- ============================================================
-- REQUIRED INDEX CONTRACTS
-- Future approved unrelated and security-supporting indexes remain allowed.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.inventory_transactions'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_transactions_pkey'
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
  'inventory_transactions_pkey is exact (id ASC), valid, ready, live, nonpartial, and has no included columns'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.inventory_transactions'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_transactions_idempotency_key_key'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = true
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'idempotency_key'
      AND (index_record.indoption[0] & 1) = 0
      AND index_record.indpred IS NULL
  ),
  'inventory_transactions_idempotency_key_key is exact (idempotency_key ASC), valid, ready, live, nonpartial, and has no included columns'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.inventory_transactions'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_transactions_branch_created_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND index_record.indnatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'branch_id'
      AND (index_record.indoption[0] & 1) = 0
      AND pg_get_indexdef(index_record.indexrelid, 2, true) = 'created_at'
      AND (index_record.indoption[1] & 1) = 1
      AND index_record.indpred IS NULL
  ),
  'inventory_transactions_branch_created_idx is exact (branch_id ASC, created_at DESC), valid, ready, live, nonpartial, and has no included columns'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.inventory_transactions'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_transactions_item_created_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 2
      AND index_record.indnatts = 2
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'inventory_item_id'
      AND (index_record.indoption[0] & 1) = 0
      AND pg_get_indexdef(index_record.indexrelid, 2, true) = 'created_at'
      AND (index_record.indoption[1] & 1) = 1
      AND index_record.indpred IS NULL
  ),
  'inventory_transactions_item_created_idx is exact (inventory_item_id ASC, created_at DESC), valid, ready, live, nonpartial, and has no included columns'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index AS index_record
    JOIN pg_class AS index_class ON index_class.oid = index_record.indexrelid
    JOIN pg_am AS access_method ON access_method.oid = index_class.relam
    WHERE index_record.indrelid = 'public.inventory_transactions'::regclass
      AND index_class.relnamespace = 'public'::regnamespace
      AND index_class.relname = 'inventory_transactions_order_idx'
      AND access_method.amname = 'btree'
      AND index_record.indisunique = false
      AND index_record.indisprimary = false
      AND index_record.indisvalid = true
      AND index_record.indisready = true
      AND index_record.indislive = true
      AND index_record.indnkeyatts = 1
      AND index_record.indnatts = 1
      AND pg_get_indexdef(index_record.indexrelid, 1, true) = 'order_id'
      AND (index_record.indoption[0] & 1) = 0
      AND index_record.indpred IS NULL
  ),
  'inventory_transactions_order_idx is exact (order_id ASC), valid, ready, live, nonpartial, and has no included columns'
);

-- ============================================================
-- DURABLE FIXTURE MODE
-- Future approved workflow, validation, append-only, direct-write, and security USER triggers are disabled only inside this rolled-back transaction. PostgreSQL internal foreign-key triggers remain enabled.
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.profiles
  DISABLE TRIGGER USER;

ALTER TABLE public.services
  DISABLE TRIGGER USER;

ALTER TABLE public.inventory_items
  DISABLE TRIGGER USER;

ALTER TABLE public.order_submissions
  DISABLE TRIGGER USER;

ALTER TABLE public.orders
  DISABLE TRIGGER USER;

ALTER TABLE public.release_records
  DISABLE TRIGGER USER;

ALTER TABLE public.inventory_transactions
  DISABLE TRIGGER USER;

-- ============================================================
-- CONFLICT-SAFE PREREQUISITE FIXTURES
-- ============================================================

INSERT INTO public.services (
  code, display_name, allows_registered_orders,
  allows_walk_in_orders, requires_afa, maximum_files,
  allowed_extensions, allowed_mime_types, queue_lane, estimate_mode
)
VALUES (
  'bw_print', 'B&W Print', true, true, true, 10,
  ARRAY['pdf'], ARRAY['application/pdf'], 'standard', 'queue_based'
)
ON CONFLICT (code) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.services WHERE code = 'bw_print'
    AND display_name = 'B&W Print' AND is_active = true
    AND allows_registered_orders = true
    AND allows_walk_in_orders = true
    AND requires_afa = true AND maximum_files = 10
    AND queue_lane = 'standard' AND estimate_mode = 'queue_based'),
  1::bigint,
  'B&W Print prerequisite matches its exact structural contract'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-0000-0000-000000230001', 'Inventory Transaction Main Branch 023', 'Inventory Transaction Main Address 023', true),
  ('00000000-0000-0000-0000-000000230009', 'Inventory Transaction Isolated Branch 023', 'Inventory Transaction Isolated Address 023', true)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.branches
   WHERE (id = '00000000-0000-0000-0000-000000230001'
          AND name = 'Inventory Transaction Main Branch 023'
          AND address = 'Inventory Transaction Main Address 023' AND is_active = true)
      OR (id = '00000000-0000-0000-0000-000000230009'
          AND name = 'Inventory Transaction Isolated Branch 023'
          AND address = 'Inventory Transaction Isolated Address 023' AND is_active = true)),
  2::bigint,
  'main and isolated branch prerequisites match their exact contracts'
);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000230002', 'authenticated', 'authenticated',
    'swiftpress-inventory-customer-023@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000230003', 'authenticated', 'authenticated',
    'swiftpress-inventory-admin-023@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000230004', 'authenticated', 'authenticated',
    'swiftpress-inventory-isolated-actor-023@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb, now(), now()
  )
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM auth.users
   WHERE (id = '00000000-0000-0000-0000-000000230002' AND email = 'swiftpress-inventory-customer-023@example.invalid')
      OR (id = '00000000-0000-0000-0000-000000230003' AND email = 'swiftpress-inventory-admin-023@example.invalid')
      OR (id = '00000000-0000-0000-0000-000000230004' AND email = 'swiftpress-inventory-isolated-actor-023@example.invalid')),
  3::bigint,
  'test auth-user prerequisites match their isolated identifiers and emails'
);

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000230002', 'Inventory Customer 023', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000230003', 'Inventory Branch Admin 023', 'branch_admin', '00000000-0000-0000-0000-000000230001', true),
  ('00000000-0000-0000-0000-000000230004', 'Inventory Isolated Actor 023', 'customer', NULL, true)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.profiles
   WHERE (id = '00000000-0000-0000-0000-000000230002' AND full_name = 'Inventory Customer 023' AND role = 'customer' AND branch_id IS NULL AND is_active = true)
      OR (id = '00000000-0000-0000-0000-000000230003' AND full_name = 'Inventory Branch Admin 023' AND role = 'branch_admin' AND branch_id = '00000000-0000-0000-0000-000000230001' AND is_active = true)
      OR (id = '00000000-0000-0000-0000-000000230004' AND full_name = 'Inventory Isolated Actor 023' AND role = 'customer' AND branch_id IS NULL AND is_active = true)),
  3::bigint,
  'customer, branch-admin, and isolated-actor profiles match their exact fixture contracts'
);

INSERT INTO public.inventory_items (
  id, code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold, is_active, is_provisional
)
VALUES
  ('00000000-0000-0000-0000-000000230101', 'inventory_transaction_item_023_main', 'Inventory Transaction Item 023 Main', 'structural_test', 'piece', NULL, 1.0000, 2.0000, true, false),
  ('00000000-0000-0000-0000-000000230109', 'inventory_transaction_item_023_isolated', 'Inventory Transaction Item 023 Isolated', 'structural_test', 'sheet', 'ream', 500.0000, 5.0000, true, false)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.inventory_items
   WHERE (id = '00000000-0000-0000-0000-000000230101' AND code = 'inventory_transaction_item_023_main' AND display_name = 'Inventory Transaction Item 023 Main' AND category = 'structural_test' AND base_unit = 'piece' AND reporting_unit IS NULL AND units_per_reporting_unit = 1.0000 AND default_minimum_threshold = 2.0000 AND is_active = true AND is_provisional = false)
      OR (id = '00000000-0000-0000-0000-000000230109' AND code = 'inventory_transaction_item_023_isolated' AND display_name = 'Inventory Transaction Item 023 Isolated' AND category = 'structural_test' AND base_unit = 'sheet' AND reporting_unit = 'ream' AND units_per_reporting_unit = 500.0000 AND default_minimum_threshold = 5.0000 AND is_active = true AND is_provisional = false)),
  2::bigint,
  'main and isolated inventory-item prerequisites match their exact contracts'
);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, guest_session_id, service_code,
  order_type, status, paper_size, quantity, total_pages,
  subtotal_amount, finishing_amount, addon_amount, total_amount,
  calculation_snapshot, branch_locked_at, configuration_locked_at
)
VALUES
  ('00000000-0000-0000-0000-000000230201', '00000000-0000-0000-0000-000000230001', '00000000-0000-0000-0000-000000230002', NULL, 'bw_print', 'registered', 'converted', 'a4', 1, 10, 100.00, 0.00, 0.00, 100.00, '{"source":"inventory_transactions_test_023","order":"main"}'::jsonb, '2026-02-03 00:00:00+00', '2026-02-03 00:00:00+00'),
  ('00000000-0000-0000-0000-000000230202', '00000000-0000-0000-0000-000000230001', '00000000-0000-0000-0000-000000230002', NULL, 'bw_print', 'registered', 'converted', 'a4', 1, 5, 50.00, 0.00, 0.00, 50.00, '{"source":"inventory_transactions_test_023","order":"isolated"}'::jsonb, '2026-02-04 00:00:00+00', '2026-02-04 00:00:00+00')
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.order_submissions
   WHERE (id = '00000000-0000-0000-0000-000000230201' AND branch_id = '00000000-0000-0000-0000-000000230001' AND customer_id = '00000000-0000-0000-0000-000000230002' AND guest_session_id IS NULL AND service_code = 'bw_print' AND order_type = 'registered' AND status = 'converted' AND total_amount = 100.00)
      OR (id = '00000000-0000-0000-0000-000000230202' AND branch_id = '00000000-0000-0000-0000-000000230001' AND customer_id = '00000000-0000-0000-0000-000000230002' AND guest_session_id IS NULL AND service_code = 'bw_print' AND order_type = 'registered' AND status = 'converted' AND total_amount = 50.00)),
  2::bigint,
  'main and isolated order-submission prerequisites match their exact contracts'
);

INSERT INTO public.orders (
  id, order_reference, submission_id, branch_id, customer_id,
  guest_session_id, service_code, order_type, status, queue_lane,
  quantity, paper_size, total_pages, total_amount,
  customer_display_name_snapshot, service_display_name_snapshot,
  pricing_snapshot, confirmed_at, processing_started_at, ready_at,
  completed_at, created_at, updated_at
)
VALUES
  ('00000000-0000-0000-0000-000000230301', 'INVENTORY-ORDER-023-MAIN', '00000000-0000-0000-0000-000000230201', '00000000-0000-0000-0000-000000230001', '00000000-0000-0000-0000-000000230002', NULL, 'bw_print', 'registered', 'completed', 'standard', 1, 'a4', 10, 100.00, 'Inventory Customer 023', 'B&W Print', '{"source":"inventory_transactions_test_023","order":"main"}'::jsonb, '2026-02-03 01:00:00+00', '2026-02-03 02:00:00+00', '2026-02-03 03:00:00+00', '2026-02-03 04:00:00+00', '2026-02-03 00:30:00+00', '2026-02-03 04:00:00+00'),
  ('00000000-0000-0000-0000-000000230302', 'INVENTORY-ORDER-023-ISOLATED', '00000000-0000-0000-0000-000000230202', '00000000-0000-0000-0000-000000230001', '00000000-0000-0000-0000-000000230002', NULL, 'bw_print', 'registered', 'completed', 'standard', 1, 'a4', 5, 50.00, 'Inventory Customer 023', 'B&W Print', '{"source":"inventory_transactions_test_023","order":"isolated"}'::jsonb, '2026-02-04 01:00:00+00', '2026-02-04 02:00:00+00', '2026-02-04 03:00:00+00', '2026-02-04 04:00:00+00', '2026-02-04 00:30:00+00', '2026-02-04 04:00:00+00')
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (SELECT count(*) FROM public.orders
   WHERE (id = '00000000-0000-0000-0000-000000230301' AND order_reference = 'INVENTORY-ORDER-023-MAIN' AND submission_id = '00000000-0000-0000-0000-000000230201' AND branch_id = '00000000-0000-0000-0000-000000230001' AND customer_id = '00000000-0000-0000-0000-000000230002' AND status = 'completed' AND queue_lane = 'standard')
      OR (id = '00000000-0000-0000-0000-000000230302' AND order_reference = 'INVENTORY-ORDER-023-ISOLATED' AND submission_id = '00000000-0000-0000-0000-000000230202' AND branch_id = '00000000-0000-0000-0000-000000230001' AND customer_id = '00000000-0000-0000-0000-000000230002' AND status = 'completed' AND queue_lane = 'standard')),
  2::bigint,
  'main and isolated completed-order prerequisites match their exact contracts'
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
  token_fingerprint,
  metadata,
  occurred_at
)
SELECT
  '00000000-0000-0000-0000-000000230301'::uuid,
  '00000000-0000-0000-0000-000000230001'::uuid,
  'order_released'::public.release_action_type,
  'qr_scan'::public.verification_method,
  '00000000-0000-0000-0000-000000230003'::uuid,
  'INVENTORY-ORDER-023-MAIN',
  'Inventory Customer 023',
  'registered'::public.order_type,
  'inventory_transaction_fingerprint_023_main',
  '{"source":"inventory_transactions_test_023","release":"main"}'::jsonb,
  '2026-02-03 04:00:00+00'::timestamptz
WHERE NOT EXISTS (
  SELECT 1
  FROM public.release_records
  WHERE token_fingerprint =
    'inventory_transaction_fingerprint_023_main'
)
UNION ALL
SELECT
  '00000000-0000-0000-0000-000000230301'::uuid,
  '00000000-0000-0000-0000-000000230001'::uuid,
  'order_released'::public.release_action_type,
  'pin_entry'::public.verification_method,
  '00000000-0000-0000-0000-000000230003'::uuid,
  'INVENTORY-ORDER-023-MAIN',
  'Inventory Customer 023',
  'registered'::public.order_type,
  'inventory_transaction_fingerprint_023_isolated',
  '{"source":"inventory_transactions_test_023","release":"isolated"}'::jsonb,
  '2026-02-03 04:05:00+00'::timestamptz
WHERE NOT EXISTS (
  SELECT 1
  FROM public.release_records
  WHERE token_fingerprint =
    'inventory_transaction_fingerprint_023_isolated'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE
      (
        token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        AND order_id =
          '00000000-0000-0000-0000-000000230301'
        AND branch_id =
          '00000000-0000-0000-0000-000000230001'
        AND action_type = 'order_released'
        AND verification_method = 'qr_scan'
        AND performed_by =
          '00000000-0000-0000-0000-000000230003'
      )
      OR
      (
        token_fingerprint =
          'inventory_transaction_fingerprint_023_isolated'
        AND order_id =
          '00000000-0000-0000-0000-000000230301'
        AND branch_id =
          '00000000-0000-0000-0000-000000230001'
        AND action_type = 'order_released'
        AND verification_method = 'pin_entry'
        AND performed_by =
          '00000000-0000-0000-0000-000000230003'
      )
  ),
  2::bigint,
  'main and isolated release-record prerequisites match their exact contracts'
);
-- ============================================================
-- VALID INVENTORY TRANSACTION ROWS
-- ============================================================

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  order_id,
  release_record_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key,
  reason
)
VALUES (
  '00000000-0000-0000-0000-000000230001',
  '00000000-0000-0000-0000-000000230101',
  '00000000-0000-0000-0000-000000230301',
  (
    SELECT id
    FROM public.release_records
    WHERE token_fingerprint =
      'inventory_transaction_fingerprint_023_main'
    ORDER BY id
    LIMIT 1
  ),
  'automatic_deduction',
  -2.5000,
  10.0000,
  7.5000,
  NULL,
  'inventory-transaction-023-automatic',
  NULL
);

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  order_id,
  release_record_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key,
  reason,
  metadata,
  created_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    NULL,
    'manual_restock',
    5.0000,
    7.5000,
    12.5000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-restock',
    'Approved structural restock fixture',
    '{"source":"inventory_transactions_test_023","kind":"restock"}'::jsonb,
    '2026-02-03 05:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    NULL,
    'manual_adjustment',
    -1.0000,
    12.5000,
    11.5000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-adjust-negative',
    NULL,
    '{}'::jsonb,
    '2026-02-03 06:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    NULL,
    'manual_adjustment',
    0.5000,
    11.5000,
    12.0000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-adjust-positive',
    'Approved structural positive adjustment fixture',
    '{"source":"inventory_transactions_test_023","kind":"adjustment"}'::jsonb,
    '2026-02-03 07:00:00+00'
  );

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  order_id,
  release_record_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key,
  reason
)
VALUES
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    '00000000-0000-0000-0000-000000230301',
    (
      SELECT id
      FROM public.release_records
      WHERE token_fingerprint =
        'inventory_transaction_fingerprint_023_main'
      ORDER BY id
      LIMIT 1
    ),
    'automatic_deduction',
    -0.2500,
    7.5000,
    7.2500,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-automatic-with-actor',
    'Approved automatic deduction with an optional actor'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    '00000000-0000-0000-0000-000000230301',
    (
      SELECT id
      FROM public.release_records
      WHERE token_fingerprint =
        'inventory_transaction_fingerprint_023_main'
      ORDER BY id
      LIMIT 1
    ),
    'manual_restock',
    0.7500,
    12.5000,
    13.2500,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-restock-with-references',
    NULL
  );

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key IN (
      'inventory-transaction-023-automatic',
      'inventory-transaction-023-restock',
      'inventory-transaction-023-adjust-negative',
      'inventory-transaction-023-adjust-positive',
      'inventory-transaction-023-automatic-with-actor',
      'inventory-transaction-023-restock-with-references'
    )
  ),
  6::bigint,
  'all approved transaction-type, sign, and optional-reference combinations are stored'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-automatic'
      AND branch_id =
        '00000000-0000-0000-0000-000000230001'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000230101'
      AND order_id =
        '00000000-0000-0000-0000-000000230301'
      AND release_record_id = (
        SELECT id
        FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id
        LIMIT 1
      )
      AND transaction_type = 'automatic_deduction'
      AND quantity_delta = -2.5000
      AND quantity_before = 10.0000
      AND quantity_after = 7.5000
      AND performed_by IS NULL
      AND reason IS NULL
      AND metadata = '{}'::jsonb
      AND created_at IS NOT NULL
  ),
  'automatic deduction stores the approved negative delta, order, release, nullable actor and reason, and exact balance arithmetic'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-restock'
      AND order_id IS NULL
      AND release_record_id IS NULL
      AND transaction_type = 'manual_restock'
      AND quantity_delta = 5.0000
      AND quantity_before = 7.5000
      AND quantity_after = 12.5000
      AND performed_by =
        '00000000-0000-0000-0000-000000230003'
      AND reason = 'Approved structural restock fixture'
  ),
  'manual restock stores a positive delta, required actor, and nullable order and release references'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-automatic-with-actor'
      AND order_id =
        '00000000-0000-0000-0000-000000230301'
      AND release_record_id = (
        SELECT id
        FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id
        LIMIT 1
      )
      AND transaction_type = 'automatic_deduction'
      AND quantity_delta = -0.2500
      AND quantity_before = 7.5000
      AND quantity_after = 7.2500
      AND performed_by =
        '00000000-0000-0000-0000-000000230003'
  ),
  'automatic deduction permits the optional performed_by reference when all required deduction fields are valid'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-restock-with-references'
      AND order_id =
        '00000000-0000-0000-0000-000000230301'
      AND release_record_id = (
        SELECT id
        FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id
        LIMIT 1
      )
      AND transaction_type = 'manual_restock'
      AND quantity_delta = 0.7500
      AND quantity_before = 12.5000
      AND quantity_after = 13.2500
      AND performed_by =
        '00000000-0000-0000-0000-000000230003'
      AND reason IS NULL
  ),
  'manual restock permits optional matching order and release references and a null reason when its required actor and positive delta are valid'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-adjust-negative'
      AND transaction_type = 'manual_adjustment'
      AND quantity_delta = -1.0000
      AND quantity_before = 12.5000
      AND quantity_after = 11.5000
      AND performed_by =
        '00000000-0000-0000-0000-000000230003'
      AND order_id IS NULL
      AND release_record_id IS NULL
      AND reason IS NULL
  ),
  'manual adjustment accepts an approved negative nonzero delta with the required actor'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.inventory_transactions
    WHERE idempotency_key =
        'inventory-transaction-023-adjust-positive'
      AND transaction_type = 'manual_adjustment'
      AND quantity_delta = 0.5000
      AND quantity_before = 11.5000
      AND quantity_after = 12.0000
      AND performed_by =
        '00000000-0000-0000-0000-000000230003'
  ),
  'manual adjustment accepts an approved positive nonzero delta with the required actor'
);

SELECT is(
  (
    SELECT count(DISTINCT id)
    FROM public.inventory_transactions
    WHERE idempotency_key IN (
      'inventory-transaction-023-automatic',
      'inventory-transaction-023-restock',
      'inventory-transaction-023-adjust-negative',
      'inventory-transaction-023-adjust-positive',
      'inventory-transaction-023-automatic-with-actor',
      'inventory-transaction-023-restock-with-references'
    )
      AND id IS NOT NULL
  ),
  6::bigint,
  'generated identity values are populated and distinct for valid rows'
);
-- ============================================================
-- NOT-NULL REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      NULL,
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-branch'
    )
  $$,
  '23502',
  NULL::text,
  'branch_id is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      NULL,
      'manual_restock', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-item'
    )
  $$,
  '23502',
  NULL::text,
  'inventory_item_id is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      NULL, 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-type'
    )
  $$,
  '23502',
  NULL::text,
  'transaction_type is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', NULL, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-delta'
    )
  $$,
  '23502',
  NULL::text,
  'quantity_delta is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, NULL, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-before'
    )
  $$,
  '23502',
  NULL::text,
  'quantity_before is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 0.0000, NULL,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-after'
    )
  $$,
  '23502',
  NULL::text,
  'quantity_after is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'idempotency_key is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key, metadata
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-metadata',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'metadata is required'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key, created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-null-created-at',
      NULL
    )
  $$,
  '23502',
  NULL::text,
  'created_at is required'
);
-- ============================================================
-- BASIC QUANTITY AND ARITHMETIC REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_adjustment', 0.0000, 5.0000, 5.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-zero-delta'
    )
  $$,
  '23514',
  NULL::text,
  'zero quantity_delta is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, -1.0000, 0.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-negative-before'
    )
  $$,
  '23514',
  NULL::text,
  'negative quantity_before is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, order_id, release_record_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      '00000000-0000-0000-0000-000000230301',
      (
        SELECT id
        FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id
        LIMIT 1
      ),
      'automatic_deduction', -2.0000, 1.0000, -1.0000,
      'inventory-transaction-023-negative-after'
    )
  $$,
  '23514',
  NULL::text,
  'negative quantity_after is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 2.0000, 1.0000, 4.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-bad-arithmetic'
    )
  $$,
  '23514',
  NULL::text,
  'quantity_after must equal quantity_before plus quantity_delta'
);

-- ============================================================
-- TRANSACTION-TYPE RULE REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, order_id, release_record_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      '00000000-0000-0000-0000-000000230301',
      (
        SELECT id FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id LIMIT 1
      ),
      'automatic_deduction', 1.0000, 5.0000, 6.0000,
      'inventory-transaction-023-auto-positive'
    )
  $$,
  '23514',
  NULL::text,
  'automatic deduction requires a negative delta'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, release_record_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      (
        SELECT id FROM public.release_records
        WHERE token_fingerprint =
          'inventory_transaction_fingerprint_023_main'
        ORDER BY id LIMIT 1
      ),
      'automatic_deduction', -1.0000, 5.0000, 4.0000,
      'inventory-transaction-023-auto-no-order'
    )
  $$,
  '23514',
  NULL::text,
  'automatic deduction requires order_id'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, order_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      '00000000-0000-0000-0000-000000230301',
      'automatic_deduction', -1.0000, 5.0000, 4.0000,
      'inventory-transaction-023-auto-no-release'
    )
  $$,
  '23514',
  NULL::text,
  'automatic deduction requires release_record_id'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', -1.0000, 5.0000, 4.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-restock-negative'
    )
  $$,
  '23514',
  NULL::text,
  'manual restock requires a positive delta'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 5.0000, 6.0000,
      'inventory-transaction-023-restock-no-actor'
    )
  $$,
  '23514',
  NULL::text,
  'manual restock requires performed_by'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_adjustment', 1.0000, 5.0000, 6.0000,
      'inventory-transaction-023-adjust-no-actor'
    )
  $$,
  '23514',
  NULL::text,
  'manual adjustment requires performed_by'
);
-- ============================================================
-- FOREIGN-KEY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000239901',
      '00000000-0000-0000-0000-000000230101',
      'manual_adjustment', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-unknown-branch'
    )
  $$,
  '23503',
  NULL::text,
  'unknown branch_id is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000239902',
      'manual_adjustment', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-unknown-item'
    )
  $$,
  '23503',
  NULL::text,
  'unknown inventory_item_id is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, order_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      '00000000-0000-0000-0000-000000239903',
      'manual_adjustment', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-unknown-order'
    )
  $$,
  '23503',
  NULL::text,
  'unknown order_id is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, release_record_id,
      transaction_type, quantity_delta, quantity_before,
      quantity_after, performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      9223372036854775000,
      'manual_adjustment', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-unknown-release'
    )
  $$,
  '23503',
  NULL::text,
  'unknown release_record_id is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_adjustment', 1.0000, 0.0000, 1.0000,
      '00000000-0000-0000-0000-000000239905',
      'inventory-transaction-023-unknown-actor'
    )
  $$,
  '23503',
  NULL::text,
  'unknown performed_by profile is rejected'
);

-- ============================================================
-- GLOBAL IDEMPOTENCY REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, transaction_type,
      quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key
    )
    VALUES (
      '00000000-0000-0000-0000-000000230001',
      '00000000-0000-0000-0000-000000230101',
      'manual_restock', 1.0000, 7.5000, 8.5000,
      '00000000-0000-0000-0000-000000230003',
      'inventory-transaction-023-automatic'
    )
  $$,
  '23505',
  NULL::text,
  'idempotency_key cannot be reused across transaction types'
);

-- ============================================================
-- ISOLATED PARENT-DELETE RESTRICTION FIXTURES
--
-- These rows use optional order and release references only to
-- exercise their structural foreign keys. They do not define
-- future workflow authorization or semantic pairing rules.
-- ============================================================

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  order_id,
  release_record_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key
)
VALUES
  (
    '00000000-0000-0000-0000-000000230009',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    NULL,
    'manual_adjustment',
    1.0000,
    0.0000,
    1.0000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-branch-delete-restrict'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230109',
    NULL,
    NULL,
    'manual_adjustment',
    1.0000,
    0.0000,
    1.0000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-item-delete-restrict'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    '00000000-0000-0000-0000-000000230302',
    NULL,
    'manual_adjustment',
    1.0000,
    0.0000,
    1.0000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-order-delete-restrict'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    (
      SELECT id
      FROM public.release_records
      WHERE token_fingerprint =
        'inventory_transaction_fingerprint_023_isolated'
      ORDER BY id
      LIMIT 1
    ),
    'manual_adjustment',
    1.0000,
    0.0000,
    1.0000,
    '00000000-0000-0000-0000-000000230003',
    'inventory-transaction-023-release-delete-restrict'
  ),
  (
    '00000000-0000-0000-0000-000000230001',
    '00000000-0000-0000-0000-000000230101',
    NULL,
    NULL,
    'manual_adjustment',
    1.0000,
    0.0000,
    1.0000,
    '00000000-0000-0000-0000-000000230004',
    'inventory-transaction-023-profile-delete-restrict'
  );

SELECT throws_ok(
  $$
    DELETE FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000230009'
  $$,
  '23503',
  NULL::text,
  'branch referenced by inventory_transactions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.inventory_items
    WHERE id =
      '00000000-0000-0000-0000-000000230109'
  $$,
  '23503',
  NULL::text,
  'inventory item referenced by inventory_transactions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.orders
    WHERE id =
      '00000000-0000-0000-0000-000000230302'
  $$,
  '23503',
  NULL::text,
  'order referenced by inventory_transactions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.release_records
    WHERE token_fingerprint =
      'inventory_transaction_fingerprint_023_isolated'
  $$,
  '23503',
  NULL::text,
  'release record referenced by inventory_transactions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000230004'
  $$,
  '23503',
  NULL::text,
  'actor profile referenced by inventory_transactions cannot be deleted'
);


-- Non-human System ledger has no fabricated actor/order/release.
SELECT lives_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,reason,metadata)
VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',2,-1,1,'test023-system-valid','Trusted correction','{"source":"test023"}')$$,'valid negative System adjustment accepted');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-actor','00000000-0000-0000-0000-000000230003',NULL,NULL,'reason','{"source":"test023"}')$$,'23514',NULL::text,'System rejects actor');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-order',NULL,(SELECT id FROM public.orders LIMIT 1),NULL,'reason','{"source":"test023"}')$$,'23514',NULL::text,'System rejects order');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-release',NULL,NULL,(SELECT id FROM public.release_records LIMIT 1),'reason','{"source":"test023"}')$$,'23514',NULL::text,'System rejects release');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-reason-null',NULL,NULL,NULL,NULL,'{"source":"test023"}')$$,'23514',NULL::text,'System rejects reason-null');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-reason-blank',NULL,NULL,NULL,'  ','{"source":"test023"}')$$,'23514',NULL::text,'System rejects reason-blank');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,performed_by,order_id,release_record_id,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,1,'test023-system-metadata-empty',NULL,NULL,NULL,'reason','{}')$$,'23514',NULL::text,'System rejects metadata-empty');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,0,0,'test023-system-0-0','reason','{"source":"test023"}')$$,'23514',NULL::text,'System rejects zero delta');
SELECT throws_ok($$INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,reason,metadata) VALUES('00000000-0000-0000-0000-000000230001','00000000-0000-0000-0000-000000230101','system_adjustment',0,1,2,'test023-system-1-2','reason','{"source":"test023"}')$$,'23514',NULL::text,'System rejects invalid arithmetic');

SELECT * FROM finish();

-- Fixture rows and transactional USER-trigger changes roll back.
-- Identity sequence values may remain advanced because PostgreSQL
-- sequences are nontransactional; identity gaps are valid.
ROLLBACK;
