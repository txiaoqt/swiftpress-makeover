BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION IDENTITY AND SECURITY CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.initialize_new_inventory_item_for_branches()'
  ) IS NOT NULL,
  'initialize_new_inventory_item_for_branches function exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname =
        'initialize_new_inventory_item_for_branches'
  ),
  1::bigint,
  'initialize_new_inventory_item_for_branches has exactly one identity and no overloads'
);

SELECT is(
  (
    SELECT function_record.prorettype
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
  ),
  'pg_catalog.trigger'::regtype::oid,
  'initialize_new_inventory_item_for_branches returns trigger'
);

SELECT is(
  (
    SELECT language_record.lanname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid = function_record.prolang
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
  ),
  'plpgsql'::text,
  'initialize_new_inventory_item_for_branches uses plpgsql'
);

SELECT is(
  (
    SELECT owner_record.rolname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid = function_record.proowner
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
  ),
  'swiftpress_function_owner'::text,
  'initialize_new_inventory_item_for_branches is owned by swiftpress_function_owner'
);

SELECT is(
  (
    SELECT function_record.prosecdef
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
  ),
  true,
  'initialize_new_inventory_item_for_branches is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT function_record.proconfig
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'initialize_new_inventory_item_for_branches has the exact safe search_path'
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
    WHERE function_record.oid = to_regprocedure(
      'public.initialize_new_inventory_item_for_branches()'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute initialize_new_inventory_item_for_branches'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.initialize_new_inventory_item_for_branches()',
    'EXECUTE'
  ),
  'anon cannot execute initialize_new_inventory_item_for_branches directly'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.initialize_new_inventory_item_for_branches()',
    'EXECUTE'
  ),
  'authenticated cannot execute initialize_new_inventory_item_for_branches directly'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.initialize_new_inventory_item_for_branches()',
    'EXECUTE'
  ),
  'service_role cannot execute initialize_new_inventory_item_for_branches directly'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_function_owner',
    'public.initialize_new_inventory_item_for_branches()',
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
  'swiftpress_function_owner does not retain CREATE on public'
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
    'public.branches',
    'id',
    'SELECT'
  ),
  'swiftpress_function_owner can read branch ids'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'branch_id',
    'INSERT'
  ),
  'swiftpress_function_owner can insert branch ids into branch_inventory'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'inventory_item_id',
    'INSERT'
  ),
  'swiftpress_function_owner can insert inventory item ids into branch_inventory'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.branch_inventory',
    'minimum_threshold',
    'INSERT'
  ),
  'swiftpress_function_owner can insert minimum thresholds into branch_inventory'
);

-- ============================================================
-- EXACT TRIGGER CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_items'::regclass
      AND trigger_record.tgname =
        'initialize_item_for_branches_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  1::bigint,
  'inventory_items has exactly one initialize_item_for_branches_after_insert trigger'
);

SELECT is(
  (
    SELECT trigger_record.tgrelid
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_items'::regclass
      AND trigger_record.tgname =
        'initialize_item_for_branches_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  'public.inventory_items'::regclass::oid,
  'inventory initialization trigger is attached to inventory_items'
);

SELECT is(
  (
    SELECT trigger_record.tgfoid
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_items'::regclass
      AND trigger_record.tgname =
        'initialize_item_for_branches_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  to_regprocedure(
    'public.initialize_new_inventory_item_for_branches()'
  )::oid,
  'inventory initialization trigger executes the approved function'
);

SELECT is(
  (
    SELECT trigger_record.tgtype
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_items'::regclass
      AND trigger_record.tgname =
        'initialize_item_for_branches_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  5::smallint,
  'inventory initialization trigger is AFTER INSERT FOR EACH ROW'
);

SELECT is(
  (
    SELECT trigger_record.tgenabled::text
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_items'::regclass
      AND trigger_record.tgname =
        'initialize_item_for_branches_after_insert'
      AND NOT trigger_record.tgisinternal
  ),
  'O'::text,
  'inventory initialization trigger is enabled normally'
);

-- ============================================================
-- BEHAVIORAL FIXTURES
-- ============================================================

CREATE TEMP TABLE initial_inventory_transaction_count
ON COMMIT DROP
AS
SELECT count(*)::bigint AS row_count
FROM public.inventory_transactions;

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000260201',
    'Initialize Item Branch 026 Active',
    'Initialization Test Address 026 Active',
    true
  ),
  (
    '00000000-0000-0000-0000-000000260202',
    'Initialize Item Branch 026 Inactive',
    'Initialization Test Address 026 Inactive',
    false
  );

ALTER TABLE public.branches
  ENABLE TRIGGER USER;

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
VALUES (
  '00000000-0000-0000-0000-000000260101',
  'initialize_item_active_026',
  'Initialize Item Active 026',
  'initialization_test',
  'piece',
  NULL,
  1.0000,
  4.2500,
  true,
  false
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
      '00000000-0000-0000-0000-000000260101'
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'a new inventory item receives one balance row for every current branch'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000260201'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
  ),
  'an active branch receives the new inventory item'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000260202'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
  ),
  'an inactive branch receives the new inventory item'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
      AND minimum_threshold = 4.2500
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'the new item default minimum threshold is copied to every branch'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
      AND quantity_on_hand = 0.0000
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'every new item balance begins at zero'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
      AND created_at IS NOT NULL
      AND updated_at IS NOT NULL
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'every new item balance receives required timestamps'
);

ALTER TABLE public.branch_inventory
  DISABLE TRIGGER USER;

UPDATE public.branch_inventory
SET quantity_on_hand = 7.5000
WHERE branch_id =
    '00000000-0000-0000-0000-000000260201'
  AND inventory_item_id =
    '00000000-0000-0000-0000-000000260101';

ALTER TABLE public.branch_inventory
  ENABLE TRIGGER USER;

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
    '00000000-0000-0000-0000-000000260102',
    'initialize_item_inactive_026',
    'Initialize Item Inactive 026',
    'initialization_test',
    'piece',
    NULL,
    1.0000,
    5.5000,
    false,
    false
  ),
  (
    '00000000-0000-0000-0000-000000260103',
    'initialize_item_provisional_026',
    'Initialize Item Provisional 026',
    'initialization_test',
    'piece',
    NULL,
    1.0000,
    6.7500,
    true,
    true
  );

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
      '00000000-0000-0000-0000-000000260102'
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'an inactive new inventory item is initialized across all branches'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
      '00000000-0000-0000-0000-000000260103'
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'a provisional new inventory item is initialized across all branches'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
        '00000000-0000-0000-0000-000000260102'
      AND minimum_threshold = 5.5000
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'inactive item thresholds are copied exactly'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id =
        '00000000-0000-0000-0000-000000260103'
      AND minimum_threshold = 6.7500
  ),
  (
    SELECT count(*)
    FROM public.branches
  ),
  'provisional item thresholds are copied exactly'
);

SELECT ok(
  (
    SELECT bool_and(
      CASE
        WHEN id =
          '00000000-0000-0000-0000-000000260101'
        THEN is_active AND NOT is_provisional
        WHEN id =
          '00000000-0000-0000-0000-000000260102'
        THEN NOT is_active AND NOT is_provisional
        WHEN id =
          '00000000-0000-0000-0000-000000260103'
        THEN is_active AND is_provisional
        ELSE false
      END
    )
    FROM public.inventory_items
    WHERE id IN (
      '00000000-0000-0000-0000-000000260101',
      '00000000-0000-0000-0000-000000260102',
      '00000000-0000-0000-0000-000000260103'
    )
  ),
  'inventory item lifecycle flags remain unchanged by initialization'
);

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id =
        '00000000-0000-0000-0000-000000260201'
      AND inventory_item_id =
        '00000000-0000-0000-0000-000000260101'
  ),
  7.5000::numeric,
  'later item initialization does not change an existing balance'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.branch_inventory
    WHERE inventory_item_id IN (
      '00000000-0000-0000-0000-000000260101',
      '00000000-0000-0000-0000-000000260102',
      '00000000-0000-0000-0000-000000260103'
    )
  ),
  (
    SELECT count(*) * 3
    FROM public.branches
  ),
  'three new items produce exactly three balance rows per branch'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
  ),
  (
    SELECT row_count
    FROM initial_inventory_transaction_count
  ),
  'new-item initialization creates no inventory transaction rows'
);

SELECT * FROM finish();

ROLLBACK;