BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT extensions.no_plan();

-- ============================================================
-- FUNCTION CATALOG CONTRACT
-- ============================================================

SELECT extensions.has_function(
    'public',
    'activate_branch',
    ARRAY['uuid'],
    'activate_branch(uuid) exists'
);

SELECT extensions.has_function(
    'public',
    'deactivate_branch',
    ARRAY['uuid'],
    'deactivate_branch(uuid) exists'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
    ),
    2,
    'exactly the two approved branch lifecycle function identities exist'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.sum(function_record.pronargs)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
    ),
    2,
    'each branch lifecycle function has exactly one formal argument'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND function_record.prorettype =
              'pg_catalog.void'::pg_catalog.regtype
    ),
    2,
    'both branch lifecycle functions return void'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        JOIN pg_catalog.pg_language AS language_record
          ON language_record.oid = function_record.prolang
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND language_record.lanname = 'plpgsql'
    ),
    2,
    'both branch lifecycle functions use PL/pgSQL'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        JOIN pg_catalog.pg_roles AS owner_record
          ON owner_record.oid = function_record.proowner
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND owner_record.rolname =
              'swiftpress_function_owner'
    ),
    2,
    'both branch lifecycle functions use the protected non-login owner'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND function_record.prosecdef = true
    ),
    2,
    'both branch lifecycle functions are SECURITY DEFINER'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND function_record.provolatile = 'v'
    ),
    2,
    'both branch lifecycle functions are VOLATILE'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND function_record.proconfig = ARRAY[
              'search_path=pg_catalog'
          ]::text[]
    ),
    2,
    'both branch lifecycle functions use only pg_catalog in search_path'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND pg_catalog.pg_get_functiondef(
              function_record.oid
          ) ~* 'FOR[[:space:]]+UPDATE'
    ),
    2,
    'both branch lifecycle functions lock the target branch row'
);

-- ============================================================
-- FUNCTION EXECUTION ACL CONTRACT
-- ============================================================

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        CROSS JOIN LATERAL pg_catalog.aclexplode(
            COALESCE(
                function_record.proacl,
                pg_catalog.acldefault(
                    'f',
                    function_record.proowner
                )
            )
        ) AS acl_record
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND acl_record.grantee = 0
          AND acl_record.privilege_type = 'EXECUTE'
    ),
    0,
    'PUBLIC cannot execute either branch lifecycle function'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        CROSS JOIN LATERAL pg_catalog.aclexplode(
            COALESCE(
                function_record.proacl,
                pg_catalog.acldefault(
                    'f',
                    function_record.proowner
                )
            )
        ) AS acl_record
        JOIN pg_catalog.pg_roles AS grantee_record
          ON grantee_record.oid = acl_record.grantee
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND grantee_record.rolname = 'anon'
          AND acl_record.privilege_type = 'EXECUTE'
    ),
    0,
    'anon cannot execute either branch lifecycle function'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        CROSS JOIN LATERAL pg_catalog.aclexplode(
            COALESCE(
                function_record.proacl,
                pg_catalog.acldefault(
                    'f',
                    function_record.proowner
                )
            )
        ) AS acl_record
        JOIN pg_catalog.pg_roles AS grantee_record
          ON grantee_record.oid = acl_record.grantee
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND grantee_record.rolname = 'authenticated'
          AND acl_record.privilege_type = 'EXECUTE'
    ),
    2,
    'authenticated receives explicit EXECUTE on both functions'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_proc AS function_record
        JOIN pg_catalog.pg_namespace AS namespace_record
          ON namespace_record.oid = function_record.pronamespace
        CROSS JOIN LATERAL pg_catalog.aclexplode(
            COALESCE(
                function_record.proacl,
                pg_catalog.acldefault(
                    'f',
                    function_record.proowner
                )
            )
        ) AS acl_record
        JOIN pg_catalog.pg_roles AS grantee_record
          ON grantee_record.oid = acl_record.grantee
        WHERE namespace_record.nspname = 'public'
          AND function_record.proname IN (
              'activate_branch',
              'deactivate_branch'
          )
          AND grantee_record.rolname = 'service_role'
          AND acl_record.privilege_type = 'EXECUTE'
    ),
    0,
    'service_role receives no direct EXECUTE grant'
);

SELECT extensions.ok(
    pg_catalog.has_function_privilege(
        'swiftpress_function_owner',
        'public.activate_branch(uuid)',
        'EXECUTE'
    )
    AND pg_catalog.has_function_privilege(
        'swiftpress_function_owner',
        'public.deactivate_branch(uuid)',
        'EXECUTE'
    ),
    'the protected owner retains execution through function ownership'
);

-- ============================================================
-- LEAST-PRIVILEGE OWNER CONTRACT
-- ============================================================

SELECT extensions.ok(
    pg_catalog.has_schema_privilege(
        'swiftpress_function_owner',
        'public',
        'USAGE'
    ),
    'the protected owner can use schema public'
);

SELECT extensions.ok(
    NOT pg_catalog.has_schema_privilege(
        'swiftpress_function_owner',
        'public',
        'CREATE'
    ),
    'the protected owner does not retain CREATE on schema public'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'id',
        'SELECT'
    ),
    'the protected owner can read branches.id'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'is_active',
        'SELECT'
    ),
    'the protected owner can read branches.is_active'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'is_active',
        'UPDATE'
    ),
    'the protected owner can update branches.is_active'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'name',
        'UPDATE'
    ),
    'the protected owner cannot update branches.name'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'address',
        'UPDATE'
    ),
    'the protected owner cannot update branches.address'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'queue_paused',
        'UPDATE'
    ),
    'the protected owner cannot update branches.queue_paused'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'queue_paused_at',
        'UPDATE'
    ),
    'the protected owner cannot update branches.queue_paused_at'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'queue_paused_by',
        'UPDATE'
    ),
    'the protected owner cannot update branches.queue_paused_by'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'queue_resumed_at',
        'UPDATE'
    ),
    'the protected owner cannot update branches.queue_resumed_at'
);

SELECT extensions.ok(
    NOT pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.branches',
        'queue_resumed_by',
        'UPDATE'
    ),
    'the protected owner cannot update branches.queue_resumed_by'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.profiles',
        'id',
        'SELECT'
    ),
    'the protected owner retains SELECT on profiles.id'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.profiles',
        'role',
        'SELECT'
    ),
    'the protected owner retains SELECT on profiles.role'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.profiles',
        'branch_id',
        'SELECT'
    ),
    'the protected owner retains SELECT on profiles.branch_id'
);

SELECT extensions.ok(
    pg_catalog.has_column_privilege(
        'swiftpress_function_owner',
        'public.profiles',
        'is_active',
        'SELECT'
    ),
    'the protected owner retains SELECT on profiles.is_active'
);

SELECT extensions.is(
    (
        SELECT pg_catalog.count(*)::integer
        FROM pg_catalog.pg_auth_members AS membership_record
        JOIN pg_catalog.pg_roles AS granted_role
          ON granted_role.oid = membership_record.roleid
        WHERE granted_role.rolname =
              'swiftpress_function_owner'
          AND (
              membership_record.inherit_option
              OR membership_record.set_option
          )
    ),
    0,
    'no persistent role membership can inherit or assume the protected owner'
);

-- ============================================================
-- TRANSACTIONAL FIXTURES
-- ============================================================

ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.branches DISABLE TRIGGER USER;

UPDATE public.profiles
SET is_active = false
WHERE role = 'super_admin'::public.user_role
  AND is_active = true;

INSERT INTO public.branches (
    id,
    name,
    address,
    is_active
)
VALUES
    (
        '00000000-0000-0000-0000-000000290001',
        'SwiftPress Test 029 Activatable Branch',
        'Test Address 029-01',
        false
    ),
    (
        '00000000-0000-0000-0000-000000290002',
        'SwiftPress Test 029 Zero Admin Branch',
        'Test Address 029-02',
        false
    ),
    (
        '00000000-0000-0000-0000-000000290003',
        'SwiftPress Test 029 Inactive Admin Branch',
        'Test Address 029-03',
        false
    ),
    (
        '00000000-0000-0000-0000-000000290004',
        'SwiftPress Test 029 Active Branch',
        'Test Address 029-04',
        true
    ),
    (
        '00000000-0000-0000-0000-000000290005',
        'SwiftPress Test 029 Active Zero Admin Branch',
        'Test Address 029-05',
        true
    )
ON CONFLICT (id) DO UPDATE
SET
    name = EXCLUDED.name,
    address = EXCLUDED.address,
    is_active = EXCLUDED.is_active;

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
VALUES
    (
        '00000000-0000-0000-0000-000000290101',
        'authenticated',
        'authenticated',
        'test029-super-admin@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290102',
        'authenticated',
        'authenticated',
        'test029-customer@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290103',
        'authenticated',
        'authenticated',
        'test029-branch-admin-1@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290104',
        'authenticated',
        'authenticated',
        'test029-inactive-branch-admin@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290105',
        'authenticated',
        'authenticated',
        'test029-branch-admin-4@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290106',
        'authenticated',
        'authenticated',
        'test029-inactive-super-admin@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    ),
    (
        '00000000-0000-0000-0000-000000290107',
        'authenticated',
        'authenticated',
        'test029-no-profile@swiftpress.invalid',
        'test-only',
        pg_catalog.now(),
        '{}'::jsonb,
        '{}'::jsonb,
        pg_catalog.now(),
        pg_catalog.now()
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (
    id,
    full_name,
    role,
    branch_id,
    is_active
)
VALUES
    (
        '00000000-0000-0000-0000-000000290101',
        'Test 029 Active Super Admin',
        'super_admin'::public.user_role,
        NULL,
        true
    ),
    (
        '00000000-0000-0000-0000-000000290102',
        'Test 029 Active Customer',
        'customer'::public.user_role,
        NULL,
        true
    ),
    (
        '00000000-0000-0000-0000-000000290103',
        'Test 029 Active Branch Admin One',
        'branch_admin'::public.user_role,
        '00000000-0000-0000-0000-000000290001',
        true
    ),
    (
        '00000000-0000-0000-0000-000000290104',
        'Test 029 Inactive Branch Admin',
        'branch_admin'::public.user_role,
        '00000000-0000-0000-0000-000000290003',
        false
    ),
    (
        '00000000-0000-0000-0000-000000290105',
        'Test 029 Active Branch Admin Four',
        'branch_admin'::public.user_role,
        '00000000-0000-0000-0000-000000290004',
        true
    ),
    (
        '00000000-0000-0000-0000-000000290106',
        'Test 029 Inactive Super Admin',
        'super_admin'::public.user_role,
        NULL,
        false
    )
ON CONFLICT (id) DO UPDATE
SET
    full_name = EXCLUDED.full_name,
    role = EXCLUDED.role,
    branch_id = EXCLUDED.branch_id,
    is_active = EXCLUDED.is_active;

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;

-- ============================================================
-- AUTHORIZATION FAILURE BEHAVIOR
-- ============================================================

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '',
    true
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an unauthenticated request cannot activate a branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an unauthenticated request cannot deactivate a branch'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    false,
    'an unauthorized activation attempt leaves the branch unchanged'
);

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000290102',
    true
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an active customer cannot activate a branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an active customer cannot deactivate a branch'
);

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000290103',
    true
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an active Branch Admin cannot activate a branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an active Branch Admin cannot deactivate a branch'
);

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000290106',
    true
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an inactive Super Admin cannot activate a branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an inactive Super Admin cannot deactivate a branch'
);

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000290107',
    true
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an authenticated user without a SwiftPress profile cannot activate a branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    '42501',
    'SwiftPress branch lifecycle operations require an active Super Admin profile',
    'an authenticated user without a SwiftPress profile cannot deactivate a branch'
);

-- ============================================================
-- ACTIVE SUPER ADMIN BEHAVIOR
-- ============================================================

SELECT pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000290101',
    true
);

SELECT extensions.throws_ok(
    $$SELECT public.activate_branch(NULL)$$,
    '22004',
    'SwiftPress branch identifier must not be NULL',
    'activate_branch rejects a NULL branch identifier'
);

SELECT extensions.throws_ok(
    $$SELECT public.deactivate_branch(NULL)$$,
    '22004',
    'SwiftPress branch identifier must not be NULL',
    'deactivate_branch rejects a NULL branch identifier'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000299999'
    )
    $$,
    'P0002',
    'SwiftPress branch 00000000-0000-0000-0000-000000299999 does not exist',
    'activate_branch rejects an unknown branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000299999'
    )
    $$,
    'P0002',
    'SwiftPress branch 00000000-0000-0000-0000-000000299999 does not exist',
    'deactivate_branch rejects an unknown branch'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290002'
    )
    $$,
    '55000',
    'SwiftPress branch 00000000-0000-0000-0000-000000290002 requires exactly one active Branch Admin before activation; found 0',
    'a branch with no active Branch Admin cannot be activated'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290002'
    ),
    false,
    'the zero-admin branch remains inactive after rejected activation'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290003'
    )
    $$,
    '55000',
    'SwiftPress branch 00000000-0000-0000-0000-000000290003 requires exactly one active Branch Admin before activation; found 0',
    'an inactive Branch Admin does not satisfy branch activation'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290003'
    ),
    false,
    'the inactive-admin branch remains inactive after rejected activation'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    'an active Super Admin can activate a branch with exactly one active Branch Admin'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    true,
    'the valid target branch becomes active'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    'repeating a valid activation is idempotent'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    true,
    'the branch remains active after repeated activation'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.profiles
        WHERE id =
              '00000000-0000-0000-0000-000000290103'
    ),
    true,
    'activation does not modify the assigned Branch Admin profile'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    'an active Super Admin can deactivate an active branch'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    false,
    'the target branch becomes inactive'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.profiles
        WHERE id =
              '00000000-0000-0000-0000-000000290103'
    ),
    true,
    'deactivation does not deactivate the assigned Branch Admin profile'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    'repeating branch deactivation is idempotent'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    false,
    'the branch remains inactive after repeated deactivation'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290001'
    )
    $$,
    'a properly staffed inactive branch can be reactivated'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290001'
    ),
    true,
    'the properly staffed branch is active again'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290004'
    )
    $$,
    'deactivation succeeds for another active branch'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290004'
    ),
    false,
    'the second active branch becomes inactive'
);

SELECT extensions.ok(
    EXISTS (
        SELECT 1
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290004'
    ),
    'deactivation preserves the branch row'
);

SELECT extensions.ok(
    EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id =
              '00000000-0000-0000-0000-000000290105'
    ),
    'deactivation preserves the assigned Branch Admin profile row'
);

SELECT extensions.throws_ok(
    $$
    SELECT public.activate_branch(
        '00000000-0000-0000-0000-000000290005'
    )
    $$,
    '55000',
    'SwiftPress branch 00000000-0000-0000-0000-000000290005 requires exactly one active Branch Admin before activation; found 0',
    'activation validates staffing even when the target branch is already active'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290005'
    ),
    true,
    'a rejected validation does not silently deactivate an already-active branch'
);

SELECT extensions.lives_ok(
    $$
    SELECT public.deactivate_branch(
        '00000000-0000-0000-0000-000000290005'
    )
    $$,
    'deactivation does not require an active Branch Admin'
);

SELECT extensions.is(
    (
        SELECT is_active
        FROM public.branches
        WHERE id =
              '00000000-0000-0000-0000-000000290005'
    ),
    false,
    'the unstaffed branch is deactivated successfully'
);

SELECT extensions.finish();

ROLLBACK;