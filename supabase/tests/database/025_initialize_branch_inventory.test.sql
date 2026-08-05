BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION IDENTITY AND SECURITY CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure('public.initialize_branch_inventory()') IS NOT NULL,
  'initialize_branch_inventory function exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname = 'initialize_branch_inventory'
  ),
  1::bigint,
  'initialize_branch_inventory has exactly one function identity and no overloads'
);

SELECT is(
  (
    SELECT function_record.prorettype
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
  ),
  'pg_catalog.trigger'::regtype::oid,
  'initialize_branch_inventory returns trigger'
);

SELECT is(
  (
    SELECT language_record.lanname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid = function_record.prolang
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
  ),
  'plpgsql'::text,
  'initialize_branch_inventory uses plpgsql'
);

SELECT is(
  (
    SELECT owner_record.rolname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid = function_record.proowner
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
  ),
  'swiftpress_function_owner'::text,
  'initialize_branch_inventory is owned by swiftpress_function_owner'
);

SELECT is(
  (
    SELECT function_record.prosecdef
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
  ),
  true,
  'initialize_branch_inventory is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT function_record.proconfig
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'initialize_branch_inventory has the exact approved safe search_path'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid =
      to_regprocedure('public.initialize_branch_inventory()')
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute initialize_branch_inventory'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.initialize_branch_inventory()',
    'EXECUTE'
  ),
  'anon cannot execute initialize_branch_inventory directly'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.initialize_branch_inventory()',
    'EXECUTE'
  ),
  'authenticated cannot execute initialize_branch_inventory directly'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.initialize_branch_inventory()',
    'EXECUTE'
  ),
  'service_role cannot execute initialize_branch_inventory directly'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_function_owner',
    'public.initialize_branch_inventory()',
    'EXECUTE'
  ),
  'swiftpress_function_owner retains owner execution privilege'
);

-- ============================================================
-- REQUIRED OWNER PRIVILEGES
-- ============================================================

SELECT ok(
  has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'USAGE'
  ),
  'swiftpress_function_owner can use the public schema'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'function owner does not retain CREATE on the public schema'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid = membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid = membership_record.member
    WHERE granted_role.rolname = 'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'swiftpress_function_owner has no unsafe persistent role members'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.inventory_items',
    'id',
    'SELECT'
  ),
  'function owner can read inventory item ids'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.inventory_items',
    'default_minimum_threshold',
    'SELECT'
  ),
  'function owner can read inventory item default thresholds'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'branch_id',
    'INSERT'
  ),
  'function owner can insert branch ids into branch_inventory'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'inventory_item_id',
    'INSERT'
  ),
  'function owner can insert inventory item ids into branch_inventory'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'minimum_threshold',
    'INSERT'
  ),
  'function owner can insert minimum thresholds into branch_inventory'
);

-- ============================================================
-- EXACT TRIGGER CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.branches'::regclass
      AND trigger_record.tgname =
        'initialize_branch_inventory_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  1::bigint,
  'branches has exactly one initialize_branch_inventory_after_insert trigger'
);

SELECT is(
  (
    SELECT trigger_record.tgrelid
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.branches'::regclass
      AND trigger_record.tgname =
        'initialize_branch_inventory_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  'public.branches'::regclass::oid,
  'initialization trigger is attached to branches'
);

SELECT is(
  (
    SELECT trigger_record.tgfoid
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.branches'::regclass
      AND trigger_record.tgname =
        'initialize_branch_inventory_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  to_regprocedure('public.initialize_branch_inventory()')::oid,
  'initialization trigger executes initialize_branch_inventory'
);

SELECT is(
  (
    SELECT trigger_record.tgtype
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.branches'::regclass
      AND trigger_record.tgname =
        'initialize_branch_inventory_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  5::smallint,
  'initialization trigger is exactly AFTER INSERT FOR EACH ROW'
);

SELECT is(
  (
    SELECT trigger_record.tgenabled::text
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid = 'public.branches'::regclass
      AND trigger_record.tgname =
        'initialize_branch_inventory_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  'O'::text,
  'initialization trigger is enabled normally'
);

-- ============================================================
-- BEHAVIORAL FIXTURES
-- ============================================================

CREATE TEMP TABLE initial_inventory_transaction_count
ON COMMIT DROP
AS
SELECT count(*)::bigint AS row_count
FROM public.inventory_transactions;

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
    '00000000-0000-0000-0000-000000250101',
    'initialize_branch_active_025',
    'Initialize Branch Active 025',
    'initialization_test',
    'piece',
    NULL,
    1.0000,
    1.2500,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000250102',
    'initialize_branch_inactive_025',
    'Initialize Branch Inactive 025',
    'initialization_test',
    'piece',
    NULL,
    1.0000,
    2.5000,
    false,
    false
  ),
  (
    '00000000-0000-0000-0000-000000250103',
    'initialize_branch_provisional_025',
    'Initialize Branch Provisional 025',
    'initialization_test',
    'piece',
    NULL,
    1.0000,
    3.7500,
    true,
    true
  );

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES (
  '00000000-0000-0000-0000-000000250201',
  'Initialize Branch 025 A',
  'Initialization Test Address A'
);

SELECT is(
  (
    SELECT is_active
    FROM public.branches
    WHERE id = '00000000-0000-0000-0000-000000250201'
  ),
  false,
  'new branch remains inactive while inventory is initialized'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'new branch receives one balance row for every current inventory item'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000250102'
  ),
  'inactive inventory items receive branch balance rows'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000250103'
  ),
  'provisional inventory items receive branch balance rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory AS branch_balance
    JOIN public.inventory_items AS inventory_item
      ON inventory_item.id = branch_balance.inventory_item_id
    WHERE branch_balance.branch_id =
      '00000000-0000-0000-0000-000000250201'
      AND branch_balance.minimum_threshold =
        inventory_item.default_minimum_threshold
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'every initialized minimum threshold is copied from the inventory item default'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
      AND quantity_on_hand = 0.0000
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'every initialized inventory balance begins at zero'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'initialized balances receive their required timestamps'
);

UPDATE public.branch_inventory
SET quantity_on_hand = 9.0000
WHERE branch_id = '00000000-0000-0000-0000-000000250201'
  AND inventory_item_id =
    '00000000-0000-0000-0000-000000250101';

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES
  (
    '00000000-0000-0000-0000-000000250202',
    'Initialize Branch 025 B',
    'Initialization Test Address B'
  ),
  (
    '00000000-0000-0000-0000-000000250203',
    'Initialize Branch 025 C',
    'Initialization Test Address C'
  );

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250202'
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'first branch in a multi-row insert receives every inventory item'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250203'
  ),
  (
    SELECT count(*)
    FROM public.inventory_items
  ),
  'second branch in a multi-row insert receives every inventory item'
);

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000250201'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000250101'
  ),
  9.0000::numeric,
  'initializing later branches does not mutate an existing branch balance'
);

SELECT is(
  (
    SELECT count(*)::bigint
    FROM public.inventory_transactions
  ),
  (
    SELECT row_count
    FROM initial_inventory_transaction_count
  ),
  'branch initialization creates no inventory transaction'
);

SELECT * FROM finish();

ROLLBACK;