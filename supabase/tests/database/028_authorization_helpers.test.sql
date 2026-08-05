BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION IDENTITY AND CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure('public.current_profile_id()') IS NOT NULL,
  'current_profile_id exists'
);

SELECT ok(
  to_regprocedure('public.current_user_role()') IS NOT NULL,
  'current_user_role exists'
);

SELECT ok(
  to_regprocedure('public.current_branch_id()') IS NOT NULL,
  'current_branch_id exists'
);

SELECT ok(
  to_regprocedure('public.is_super_admin()') IS NOT NULL,
  'is_super_admin exists'
);

SELECT ok(
  to_regprocedure('public.is_branch_admin_for(uuid)') IS NOT NULL,
  'is_branch_admin_for(uuid) exists'
);

SELECT ok(
  to_regprocedure('public.can_access_branch(uuid)') IS NOT NULL,
  'can_access_branch(uuid) exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id',
        'is_super_admin',
        'is_branch_admin_for',
        'can_access_branch'
      )
  ),
  6::bigint,
  'authorization helper names have exactly six function identities and no overloads'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE (
      function_record.oid =
        to_regprocedure('public.current_profile_id()')
      AND function_record.pronargs = 0
    )
    OR (
      function_record.oid =
        to_regprocedure('public.current_user_role()')
      AND function_record.pronargs = 0
    )
    OR (
      function_record.oid =
        to_regprocedure('public.current_branch_id()')
      AND function_record.pronargs = 0
    )
    OR (
      function_record.oid =
        to_regprocedure('public.is_super_admin()')
      AND function_record.pronargs = 0
    )
    OR (
      function_record.oid =
        to_regprocedure('public.is_branch_admin_for(uuid)')
      AND function_record.pronargs = 1
    )
    OR (
      function_record.oid =
        to_regprocedure('public.can_access_branch(uuid)')
      AND function_record.pronargs = 1
    )
  ),
  6::bigint,
  'authorization helpers have the exact approved argument counts'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE (
      function_record.oid =
        to_regprocedure('public.current_profile_id()')
      AND function_record.prorettype =
        'pg_catalog.uuid'::regtype
    )
    OR (
      function_record.oid =
        to_regprocedure('public.current_user_role()')
      AND function_record.prorettype =
        'public.user_role'::regtype
    )
    OR (
      function_record.oid =
        to_regprocedure('public.current_branch_id()')
      AND function_record.prorettype =
        'pg_catalog.uuid'::regtype
    )
    OR (
      function_record.oid =
        to_regprocedure('public.is_super_admin()')
      AND function_record.prorettype =
        'pg_catalog.bool'::regtype
    )
    OR (
      function_record.oid =
        to_regprocedure('public.is_branch_admin_for(uuid)')
      AND function_record.prorettype =
        'pg_catalog.bool'::regtype
    )
    OR (
      function_record.oid =
        to_regprocedure('public.can_access_branch(uuid)')
      AND function_record.prorettype =
        'pg_catalog.bool'::regtype
    )
  ),
  6::bigint,
  'authorization helpers have the exact approved return types'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid = function_record.prolang
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()'),
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND language_record.lanname = 'sql'
  ),
  6::bigint,
  'all authorization helpers use SQL'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid = function_record.proowner
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()'),
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND owner_record.rolname =
        'swiftpress_function_owner'
  ),
  6::bigint,
  'all authorization helpers are owned by swiftpress_function_owner'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()')
    )
      AND function_record.prosecdef = true
  ),
  3::bigint,
  'the three profile-reading helpers use SECURITY DEFINER'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND function_record.prosecdef = false
  ),
  3::bigint,
  'the three decision helpers use SECURITY INVOKER'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()'),
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND function_record.provolatile = 's'
  ),
  6::bigint,
  'all authorization helpers are STABLE'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()'),
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND function_record.proconfig =
        ARRAY['search_path=pg_catalog']::text[]
  ),
  6::bigint,
  'all authorization helpers have the exact safe search_path'
);

-- ============================================================
-- EXECUTION ACCESS AND LEAST PRIVILEGE
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault(
          'f',
          function_record.proowner
        )
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()'),
      to_regprocedure('public.is_super_admin()'),
      to_regprocedure('public.is_branch_admin_for(uuid)'),
      to_regprocedure('public.can_access_branch(uuid)')
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  0::bigint,
  'PUBLIC cannot execute any authorization helper'
);

SELECT is(
  (
    SELECT count(*)
    FROM unnest(
      ARRAY[
        to_regprocedure('public.current_profile_id()'),
        to_regprocedure('public.current_user_role()'),
        to_regprocedure('public.current_branch_id()'),
        to_regprocedure('public.is_super_admin()'),
        to_regprocedure('public.is_branch_admin_for(uuid)'),
        to_regprocedure('public.can_access_branch(uuid)')
      ]
    ) AS function_identity
    WHERE has_function_privilege(
      'anon',
      function_identity::oid,
      'EXECUTE'
    )
  ),
  0::bigint,
  'anon cannot execute any authorization helper'
);

SELECT is(
  (
    SELECT count(*)
    FROM unnest(
      ARRAY[
        to_regprocedure('public.current_profile_id()'),
        to_regprocedure('public.current_user_role()'),
        to_regprocedure('public.current_branch_id()'),
        to_regprocedure('public.is_super_admin()'),
        to_regprocedure('public.is_branch_admin_for(uuid)'),
        to_regprocedure('public.can_access_branch(uuid)')
      ]
    ) AS function_identity
    WHERE has_function_privilege(
      'authenticated',
      function_identity::oid,
      'EXECUTE'
    )
  ),
  6::bigint,
  'authenticated can execute all six authorization helpers'
);

SELECT is(
  (
    SELECT count(*)
    FROM unnest(
      ARRAY[
        to_regprocedure('public.current_profile_id()'),
        to_regprocedure('public.current_user_role()'),
        to_regprocedure('public.current_branch_id()'),
        to_regprocedure('public.is_super_admin()'),
        to_regprocedure('public.is_branch_admin_for(uuid)'),
        to_regprocedure('public.can_access_branch(uuid)')
      ]
    ) AS function_identity
    WHERE has_function_privilege(
      'service_role',
      function_identity::oid,
      'EXECUTE'
    )
  ),
  0::bigint,
  'service_role receives no direct authorization-helper execution grant'
);

SELECT is(
  (
    SELECT count(*)
    FROM unnest(
      ARRAY[
        to_regprocedure('public.current_profile_id()'),
        to_regprocedure('public.current_user_role()'),
        to_regprocedure('public.current_branch_id()'),
        to_regprocedure('public.is_super_admin()'),
        to_regprocedure('public.is_branch_admin_for(uuid)'),
        to_regprocedure('public.can_access_branch(uuid)')
      ]
    ) AS function_identity
    WHERE has_function_privilege(
      'swiftpress_function_owner',
      function_identity::oid,
      'EXECUTE'
    )
  ),
  6::bigint,
  'swiftpress_function_owner retains owner execution on all helpers'
);

SELECT ok(
  has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'USAGE'
  ),
  'function owner has USAGE on public'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'function owner does not retain CREATE on public'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'auth',
    'USAGE'
  ),
  'function owner does not require USAGE on the protected auth schema'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      to_regprocedure('public.current_profile_id()'),
      to_regprocedure('public.current_user_role()'),
      to_regprocedure('public.current_branch_id()')
    )
      AND function_record.prosrc LIKE
        '%pg_catalog.current_setting%'
      AND function_record.prosrc LIKE
        '%request.jwt.claim.sub%'
      AND function_record.prosrc NOT LIKE
        '%auth.uid%'
  ),
  3::bigint,
  'all profile-reading helpers resolve the request JWT subject without an auth-schema dependency'
);

SELECT ok(
  has_type_privilege(
    'swiftpress_function_owner',
    'public.user_role',
    'USAGE'
  ),
  'function owner has USAGE on public.user_role'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'id',
    'SELECT'
  ),
  'function owner can read profiles.id'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'role',
    'SELECT'
  ),
  'function owner can read profiles.role'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'branch_id',
    'SELECT'
  ),
  'function owner can read profiles.branch_id'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'is_active',
    'SELECT'
  ),
  'function owner can read profiles.is_active'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'full_name',
    'SELECT'
  ),
  'function owner cannot read profiles.full_name'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'INSERT'
  ),
  'function owner cannot insert profiles'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'UPDATE'
  ),
  'function owner cannot update profiles'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.profiles',
    'DELETE'
  ),
  'function owner cannot delete profiles'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid = membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid = membership_record.member
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'swiftpress_function_owner has no unsafe persistent role members'
);

-- ============================================================
-- CONFLICT-SAFE AUTHORIZATION FIXTURES
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.profiles
  DISABLE TRIGGER USER;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000280001',
    'Authorization Branch A 028',
    'Authorization Address A 028',
    true
  ),
  (
    '00000000-0000-0000-0000-000000280002',
    'Authorization Branch B 028',
    'Authorization Address B 028',
    false
  )
ON CONFLICT (id) DO NOTHING;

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
    '00000000-0000-0000-0000-000000280101',
    'authenticated',
    'authenticated',
    'swiftpress-auth-customer-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000280102',
    'authenticated',
    'authenticated',
    'swiftpress-auth-branch-admin-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000280103',
    'authenticated',
    'authenticated',
    'swiftpress-auth-inactive-branch-admin-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000280104',
    'authenticated',
    'authenticated',
    'swiftpress-auth-super-admin-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000280105',
    'authenticated',
    'authenticated',
    'swiftpress-auth-inactive-super-admin-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000280106',
    'authenticated',
    'authenticated',
    'swiftpress-auth-without-profile-028@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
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
    '00000000-0000-0000-0000-000000280101',
    'Authorization Customer 028',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000280102',
    'Authorization Branch Admin 028',
    'branch_admin',
    '00000000-0000-0000-0000-000000280002',
    true
  ),
  (
    '00000000-0000-0000-0000-000000280103',
    'Inactive Authorization Branch Admin 028',
    'branch_admin',
    '00000000-0000-0000-0000-000000280001',
    false
  ),
  (
    '00000000-0000-0000-0000-000000280104',
    'Authorization Super Admin 028',
    'super_admin',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000280105',
    'Inactive Authorization Super Admin 028',
    'super_admin',
    NULL,
    false
  )
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- NO AUTHENTICATED SUBJECT
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  NULL::uuid,
  'no authenticated subject returns no current profile'
);

SELECT is(
  public.current_user_role(),
  NULL::public.user_role,
  'no authenticated subject returns no current role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'no authenticated subject returns no current branch'
);

SELECT is(
  public.is_super_admin(),
  false,
  'no authenticated subject is not a Super Admin'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'no authenticated subject is not a Branch Admin'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'no authenticated subject cannot access a branch'
);

-- ============================================================
-- ACTIVE CUSTOMER
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280101',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  '00000000-0000-0000-0000-000000280101'::uuid,
  'active customer resolves to the authenticated profile'
);

SELECT is(
  public.current_user_role(),
  'customer'::public.user_role,
  'active customer resolves to the customer role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'active customer has no assigned administrative branch'
);

SELECT is(
  public.is_super_admin(),
  false,
  'active customer is not a Super Admin'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'active customer is not a Branch Admin'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'active customer receives no administrative branch access'
);

-- ============================================================
-- ACTIVE BRANCH ADMIN
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280102',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  '00000000-0000-0000-0000-000000280102'::uuid,
  'active Branch Admin resolves to the authenticated profile'
);

SELECT is(
  public.current_user_role(),
  'branch_admin'::public.user_role,
  'active Branch Admin resolves to the branch_admin role'
);

SELECT is(
  public.current_branch_id(),
  '00000000-0000-0000-0000-000000280002'::uuid,
  'active Branch Admin resolves to the assigned inactive branch'
);

SELECT is(
  public.is_super_admin(),
  false,
  'active Branch Admin is not a Super Admin'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280002'
  ),
  true,
  'active Branch Admin matches the assigned inactive branch'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'active Branch Admin does not match another branch'
);

SELECT is(
  public.is_branch_admin_for(NULL::uuid),
  false,
  'active Branch Admin does not match a NULL branch'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280002'
  ),
  true,
  'active Branch Admin can access the assigned inactive branch'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'active Branch Admin cannot access another branch'
);

SELECT is(
  public.can_access_branch(NULL::uuid),
  false,
  'active Branch Admin cannot access a NULL branch'
);

-- ============================================================
-- INACTIVE BRANCH ADMIN
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280103',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  NULL::uuid,
  'inactive Branch Admin resolves to no current profile'
);

SELECT is(
  public.current_user_role(),
  NULL::public.user_role,
  'inactive Branch Admin resolves to no current role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'inactive Branch Admin resolves to no current branch'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'inactive Branch Admin does not receive assigned-branch authority'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'inactive Branch Admin cannot access the assigned branch'
);

-- ============================================================
-- ACTIVE SUPER ADMIN
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280104',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  '00000000-0000-0000-0000-000000280104'::uuid,
  'active Super Admin resolves to the authenticated profile'
);

SELECT is(
  public.current_user_role(),
  'super_admin'::public.user_role,
  'active Super Admin resolves to the super_admin role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'active Super Admin has no permanent branch assignment'
);

SELECT is(
  public.is_super_admin(),
  true,
  'active Super Admin is recognized'
);

SELECT is(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'active Super Admin is not misclassified as a Branch Admin'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  true,
  'active Super Admin can access branch A'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280002'
  ),
  true,
  'active Super Admin can access branch B even when it is inactive'
);

SELECT is(
  public.can_access_branch(NULL::uuid),
  false,
  'active Super Admin cannot access a NULL branch identifier'
);

-- ============================================================
-- INACTIVE SUPER ADMIN
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280105',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  NULL::uuid,
  'inactive Super Admin resolves to no current profile'
);

SELECT is(
  public.is_super_admin(),
  false,
  'inactive Super Admin is not recognized as authorized'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'inactive Super Admin cannot access a branch'
);

-- ============================================================
-- AUTHENTICATED USER WITHOUT A PROFILE
-- ============================================================

DO $block$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000280106',
    true
  );
END;
$block$;

SELECT is(
  public.current_profile_id(),
  NULL::uuid,
  'authenticated user without a SwiftPress profile resolves to no profile'
);

SELECT is(
  public.current_user_role(),
  NULL::public.user_role,
  'authenticated user without a SwiftPress profile resolves to no role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'authenticated user without a SwiftPress profile resolves to no branch'
);

SELECT is(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000280001'
  ),
  false,
  'authenticated user without a SwiftPress profile cannot access a branch'
);

SELECT * FROM finish();

ROLLBACK;