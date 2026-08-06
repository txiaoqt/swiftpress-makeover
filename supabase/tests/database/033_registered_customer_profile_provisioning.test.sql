BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- TEST-ONLY AUTH-USER INSERT HELPER
-- ============================================================

CREATE PROCEDURE pg_temp.insert_auth_user_033(
  p_id uuid,
  p_email text,
  p_provider text,
  p_user_metadata jsonb
)
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $procedure$
BEGIN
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
    p_id,
    'authenticated',
    'authenticated',
    p_email,
    '',
    CASE
      WHEN p_email IS NULL THEN NULL
      ELSE pg_catalog.now()
    END,
    pg_catalog.jsonb_build_object(
      'provider',
      p_provider,
      'providers',
      pg_catalog.jsonb_build_array(p_provider)
    ),
    COALESCE(
      p_user_metadata,
      '{}'::jsonb
    ),
    pg_catalog.now(),
    pg_catalog.now()
  );
END;
$procedure$;

-- ============================================================
-- FUNCTION CATALOG CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.provision_registered_customer_profile()'
  ) IS NOT NULL,
  'provision_registered_customer_profile exists'
);

SELECT is(
  (
    SELECT function_record.prorettype::regtype::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  'trigger'::text,
  'provisioning function returns trigger'
);

SELECT is(
  (
    SELECT language_record.lanname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid =
        function_record.prolang
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  'plpgsql'::text,
  'provisioning function uses plpgsql'
);

SELECT is(
  (
    SELECT owner_record.rolname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid =
        function_record.proowner
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  'swiftpress_function_owner'::text,
  'provisioning function has the protected owner'
);

SELECT is(
  (
    SELECT function_record.prosecdef
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  true,
  'provisioning function is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT function_record.provolatile::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  'v'::text,
  'provisioning function is VOLATILE'
);

SELECT is(
  (
    SELECT function_record.pronargs
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  0::smallint,
  'provisioning function has zero formal arguments'
);

SELECT is(
  (
    SELECT function_record.proconfig
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'provisioning function has the exact safe search_path'
);

-- ============================================================
-- TRIGGER CONTRACT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'auth.users'::regclass
      AND trigger_record.tgname =
        'provision_registered_customer_profile_after_auth_insert'
      AND trigger_record.tgfoid =
        'public.provision_registered_customer_profile()'::regprocedure
      AND trigger_record.tgtype = 5
      AND trigger_record.tgenabled = 'O'
      AND trigger_record.tgisinternal = false
  ),
  'auth.users has the approved enabled AFTER INSERT row trigger'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'auth.users'::regclass
      AND trigger_record.tgname =
        'provision_registered_customer_profile_after_auth_insert'
      AND trigger_record.tgisinternal = false
  ),
  1::bigint,
  'the provisioning trigger exists exactly once'
);

-- ============================================================
-- EXECUTION AND OWNERSHIP SECURITY
-- ============================================================

SELECT ok(
  NOT EXISTS (
    SELECT 1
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
    WHERE function_record.oid =
      to_regprocedure(
        'public.provision_registered_customer_profile()'
      )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type =
        'EXECUTE'
  ),
  'PUBLIC cannot execute the provisioning function'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.provision_registered_customer_profile()',
    'EXECUTE'
  ),
  'anon cannot execute the provisioning function directly'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.provision_registered_customer_profile()',
    'EXECUTE'
  ),
  'authenticated cannot execute the provisioning function directly'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.provision_registered_customer_profile()',
    'EXECUTE'
  ),
  'service_role cannot execute the provisioning function directly'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_function_owner',
    'public.provision_registered_customer_profile()',
    'EXECUTE'
  ),
  'protected owner retains owner execution privilege'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'protected owner does not retain CREATE on schema public'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members
      AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid =
        membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid =
        membership_record.member
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'protected owner has no unsafe persistent role members'
);

-- ============================================================
-- LEAST-PRIVILEGE TABLE ACCESS
-- ============================================================

SELECT set_eq(
  $$
    SELECT
      privilege_record.column_name::text,
      privilege_record.privilege_type::text
    FROM information_schema.column_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema = 'public'
      AND privilege_record.table_name = 'profiles'
      AND privilege_record.privilege_type = 'INSERT'
  $$,
  $$
    VALUES
      ('id'::text, 'INSERT'::text),
      ('full_name'::text, 'INSERT'::text)
  $$,
  'protected owner has exactly the approved profile INSERT columns'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.table_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema = 'public'
      AND privilege_record.table_name = 'profiles'
      AND privilege_record.privilege_type IN (
        'INSERT',
        'UPDATE',
        'DELETE',
        'TRUNCATE',
        'TRIGGER',
        'REFERENCES'
      )
  ),
  'protected owner has no table-level profile mutation privilege'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.column_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema = 'public'
      AND privilege_record.table_name = 'profiles'
      AND privilege_record.privilege_type IN (
        'UPDATE',
        'REFERENCES'
      )
  ),
  'protected owner has no profile UPDATE or REFERENCES column privilege'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'auth.users',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'auth.users',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'auth.users',
    'DELETE'
  ),
  'protected owner cannot mutate auth.users directly'
);

-- ============================================================
-- BEHAVIORAL FIXTURES
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000360001',
  'Profile Provisioning Branch 033',
  'Profile Provisioning Address 033',
  false
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360101',
  'email-customer-033@example.invalid',
  'email',
  jsonb_build_object(
    'swiftpress_account_type',
    'customer',
    'full_name',
    '  Email Customer 033  ',
    'role',
    'super_admin',
    'branch_id',
    '00000000-0000-0000-0000-000000360001',
    'is_active',
    false
  )
);

SELECT is(
  (
    SELECT row(
      profile_record.full_name,
      profile_record.role::text,
      profile_record.branch_id,
      profile_record.is_active
    )::text
    FROM public.profiles AS profile_record
    WHERE profile_record.id =
      '00000000-0000-0000-0000-000000360101'
  ),
  row(
    'Email Customer 033',
    'customer',
    NULL::uuid,
    true
  )::text,
  'email customer is provisioned with trimmed name and database authorization defaults'
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360102',
  'google-full-name-033@example.invalid',
  'google',
  jsonb_build_object(
    'full_name',
    '  Google Full Name 033  ',
    'name',
    'Ignored Google Name 033'
  )
);

SELECT is(
  (
    SELECT full_name
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000360102'
  ),
  'Google Full Name 033'::text,
  'Google signup prefers a nonblank full_name'
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360103',
  'google-name-033@example.invalid',
  'google',
  jsonb_build_object(
    'full_name',
    '   ',
    'name',
    '  Google Name Fallback 033  '
  )
);

SELECT is(
  (
    SELECT full_name
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000360103'
  ),
  'Google Name Fallback 033'::text,
  'Google signup falls back from blank full_name to name'
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360104',
  'google.email.fallback.033@example.invalid',
  'google',
  jsonb_build_object(
    'full_name',
    42,
    'name',
    NULL
  )
);

SELECT is(
  (
    SELECT full_name
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000360104'
  ),
  'google.email.fallback.033'::text,
  'Google signup falls back to the email local part'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id IN (
      '00000000-0000-0000-0000-000000360101',
      '00000000-0000-0000-0000-000000360102',
      '00000000-0000-0000-0000-000000360103',
      '00000000-0000-0000-0000-000000360104'
    )
      AND role = 'customer'
      AND branch_id IS NULL
      AND is_active = true
  ),
  4::bigint,
  'all self-service profiles use customer, no branch, and active defaults'
);

SELECT is(
  (
    SELECT count(*)
    FROM auth.users
    WHERE id IN (
      '00000000-0000-0000-0000-000000360101',
      '00000000-0000-0000-0000-000000360102',
      '00000000-0000-0000-0000-000000360103',
      '00000000-0000-0000-0000-000000360104'
    )
  ),
  4::bigint,
  'all valid self-service auth-user inserts succeed'
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360201',
  'legacy-email-033@example.invalid',
  'email',
  '{}'::jsonb
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000360201'
  ),
  'legacy email fixture without customer marker is not auto-provisioned'
);

CALL pg_temp.insert_auth_user_033(
  '00000000-0000-0000-0000-000000360202',
  'branch-admin-033@example.invalid',
  'email',
  jsonb_build_object(
    'swiftpress_account_type',
    'branch_admin',
    'full_name',
    'Branch Admin 033'
  )
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000360202'
  ),
  'staff-style email auth user is not auto-provisioned'
);

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000360202',
  'Branch Admin 033',
  'branch_admin',
  '00000000-0000-0000-0000-000000360001',
  true
);

SELECT is(
  (
    SELECT row(
      profile_record.role::text,
      profile_record.branch_id,
      profile_record.is_active
    )::text
    FROM public.profiles AS profile_record
    WHERE profile_record.id =
      '00000000-0000-0000-0000-000000360202'
  ),
  row(
    'branch_admin',
    '00000000-0000-0000-0000-000000360001'::uuid,
    true
  )::text,
  'separate protected staff provisioning remains structurally possible'
);

-- ============================================================
-- FAIL-CLOSED VALIDATION
-- ============================================================

SELECT throws_ok(
  $$
    CALL pg_temp.insert_auth_user_033(
      '00000000-0000-0000-0000-000000360301',
      'blank-name-033@example.invalid',
      'email',
      jsonb_build_object(
        'swiftpress_account_type',
        'customer',
        'full_name',
        '   '
      )
    )
  $$,
  '23514',
  NULL::text,
  'email customer signup rejects blank full_name'
);

SELECT throws_ok(
  $$
    CALL pg_temp.insert_auth_user_033(
      '00000000-0000-0000-0000-000000360302',
      'missing-name-033@example.invalid',
      'email',
      jsonb_build_object(
        'swiftpress_account_type',
        'customer'
      )
    )
  $$,
  '23514',
  NULL::text,
  'email customer signup rejects missing full_name'
);

SELECT throws_ok(
  $$
    CALL pg_temp.insert_auth_user_033(
      '00000000-0000-0000-0000-000000360303',
      'non-string-name-033@example.invalid',
      'email',
      jsonb_build_object(
        'swiftpress_account_type',
        'customer',
        'full_name',
        42
      )
    )
  $$,
  '23514',
  NULL::text,
  'email customer signup rejects non-string full_name'
);

SELECT throws_ok(
  $$
    CALL pg_temp.insert_auth_user_033(
      '00000000-0000-0000-0000-000000360304',
      NULL,
      'google',
      jsonb_build_object(
        'full_name',
        '   ',
        'name',
        NULL
      )
    )
  $$,
  '23514',
  NULL::text,
  'Google signup rejects missing usable name and email'
);

SELECT is(
  (
    SELECT count(*)
    FROM auth.users
    WHERE id IN (
      '00000000-0000-0000-0000-000000360301',
      '00000000-0000-0000-0000-000000360302',
      '00000000-0000-0000-0000-000000360303',
      '00000000-0000-0000-0000-000000360304'
    )
  ),
  0::bigint,
  'failed provisioning rolls back each auth-user insert'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id IN (
      '00000000-0000-0000-0000-000000360101',
      '00000000-0000-0000-0000-000000360102',
      '00000000-0000-0000-0000-000000360103',
      '00000000-0000-0000-0000-000000360104'
    )
  ),
  4::bigint,
  'exactly the four valid self-service profiles remain'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.profiles
    WHERE id IN (
      '00000000-0000-0000-0000-000000360201',
      '00000000-0000-0000-0000-000000360301',
      '00000000-0000-0000-0000-000000360302',
      '00000000-0000-0000-0000-000000360303',
      '00000000-0000-0000-0000-000000360304'
    )
  ),
  0::bigint,
  'ignored and rejected self-service users create no automatic profiles'
);

SELECT * FROM finish();

ROLLBACK;