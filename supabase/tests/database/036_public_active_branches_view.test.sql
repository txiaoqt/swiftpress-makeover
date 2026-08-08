BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SELECT plan(15);

-- ============================================================
-- VIEW IDENTITY
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_class AS relation_record
    JOIN pg_namespace AS namespace_record
      ON namespace_record.oid =
        relation_record.relnamespace
    WHERE namespace_record.nspname = 'public'
      AND relation_record.relname =
        'public_active_branches'
      AND relation_record.relkind = 'v'
  ),
  1::bigint,
  'public_active_branches exists exactly once as a normal view'
);

-- ============================================================
-- EXACT PUBLIC-SAFE COLUMN CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      column_record.column_name::text
      ORDER BY column_record.ordinal_position
    )
    FROM information_schema.columns AS column_record
    WHERE column_record.table_schema = 'public'
      AND column_record.table_name =
        'public_active_branches'
  ),
  ARRAY[
    'id',
    'name',
    'address'
  ]::text[],
  'public_active_branches exposes exactly id, name, and address'
);

SELECT is(
  (
    SELECT array_agg(
      column_record.udt_name::text
      ORDER BY column_record.ordinal_position
    )
    FROM information_schema.columns AS column_record
    WHERE column_record.table_schema = 'public'
      AND column_record.table_name =
        'public_active_branches'
  ),
  ARRAY[
    'uuid',
    'text',
    'text'
  ]::text[],
  'public_active_branches exposes the approved PostgreSQL types'
);

-- ============================================================
-- PUBLIC / APPLICATION ROLE PRIVILEGES
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.table_privileges AS privilege_record
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.table_name =
        'public_active_branches'
      AND privilege_record.grantee = 'PUBLIC'
  ),
  0::bigint,
  'PUBLIC has no privilege on public_active_branches'
);

SELECT ok(
  has_table_privilege(
    'anon',
    'public.public_active_branches',
    'SELECT'
  ),
  'anon has SELECT on the approved public-safe branch view'
);

SELECT ok(
  has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'SELECT'
  ),
  'authenticated has SELECT on the approved public-safe branch view'
);

SELECT ok(
  NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_active_branches',
    'TRIGGER'
  ),
  'anon has no mutation or administrative privilege on the view'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_active_branches',
    'TRIGGER'
  ),
  'authenticated has no mutation or administrative privilege on the view'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.table_privileges AS privilege_record
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.table_name =
        'public_active_branches'
      AND privilege_record.grantee IN (
        'anon',
        'authenticated'
      )
      AND privilege_record.privilege_type = 'SELECT'
      AND privilege_record.is_grantable = 'NO'
  ),
  2::bigint,
  'anon and authenticated receive exactly non-grantable SELECT access'
);

-- ============================================================
-- MIGRATION 37 BASE-TABLE LOCKDOWN PRESERVATION
-- ============================================================

SELECT ok(
  NOT has_table_privilege(
    'anon',
    'public.branches',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.branches',
    'TRIGGER'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.branches',
    'TRIGGER'
  ),
  'view access does not restore direct branches-table privileges'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_attribute AS attribute_record
    WHERE attribute_record.attrelid =
        'public.branches'::regclass
      AND attribute_record.attnum > 0
      AND NOT attribute_record.attisdropped
      AND (
        has_column_privilege(
          'anon',
          'public.branches',
          attribute_record.attname,
          'SELECT'
        )
        OR has_column_privilege(
          'authenticated',
          'public.branches',
          attribute_record.attname,
          'SELECT'
        )
      )
  ),
  'view access does not restore direct branches-column SELECT'
);

-- ============================================================
-- SCHEMA / RLS BOUNDARY
-- ============================================================

SELECT ok(
  has_schema_privilege(
    'anon',
    'public',
    'USAGE'
  )
  AND has_schema_privilege(
    'authenticated',
    'public',
    'USAGE'
  ),
  'browser-facing roles retain the schema usage needed for the safe view'
);

SELECT is(
  (
    SELECT relation_record.relrowsecurity
    FROM pg_class AS relation_record
    WHERE relation_record.oid =
      'public.branches'::regclass
  ),
  false,
  'this package does not enable RLS on public.branches'
);

-- ============================================================
-- DURABLE ACTIVE / INACTIVE BRANCH FIXTURES
--
-- Future user-defined branch triggers are outside this view
-- contract. Disable only USER triggers inside this transaction.
-- Internal PostgreSQL constraint triggers remain active.
-- ROLLBACK restores all state.
-- ============================================================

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
    '00000000-0000-0000-0000-000000360001',
    'Public Active Branch 036',
    'Public Active Branch Address 036',
    true
  ),
  (
    '00000000-0000-0000-0000-000000360002',
    'Public Inactive Branch 036',
    'Public Inactive Branch Address 036',
    false
  );

SELECT is(
  (
    SELECT
      branch_record.id::text
      || '|'
      || branch_record.name
      || '|'
      || branch_record.address
    FROM public.public_active_branches AS branch_record
    WHERE branch_record.id =
      '00000000-0000-0000-0000-000000360001'::uuid
  ),
  '00000000-0000-0000-0000-000000360001|Public Active Branch 036|Public Active Branch Address 036',
  'an active branch is exposed with exactly the approved safe values'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.public_active_branches AS branch_record
    WHERE branch_record.id =
      '00000000-0000-0000-0000-000000360002'::uuid
  ),
  0::bigint,
  'an inactive branch is excluded from public_active_branches'
);

SELECT * FROM finish();

ROLLBACK;