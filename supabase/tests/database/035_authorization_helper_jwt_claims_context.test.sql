BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap;

SELECT plan(25);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND
        pg_catalog.pg_get_function_identity_arguments(
          procedure_record.oid
        ) = ''
  ),
  3::bigint,
  'the three active-profile authorization readers exist'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid =
         procedure_record.prolang
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND language_record.lanname = 'sql'
  ),
  3::bigint,
  'the three readers remain SQL functions'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND procedure_record.provolatile = 's'
  ),
  3::bigint,
  'the three readers remain STABLE'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND procedure_record.prosecdef = true
  ),
  3::bigint,
  'the three readers remain SECURITY DEFINER'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    JOIN pg_catalog.pg_roles AS owner_role
      ON owner_role.oid =
         procedure_record.proowner
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND owner_role.rolname =
          'swiftpress_function_owner'
  ),
  3::bigint,
  'the three readers retain the protected function owner'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND procedure_record.proconfig @>
          ARRAY['search_path=pg_catalog']::text[]
  ),
  3::bigint,
  'the three readers retain the safe pg_catalog search path'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND pg_catalog.strpos(
        pg_catalog.pg_get_functiondef(
          procedure_record.oid
        ),
        'request.jwt.claims'
      ) > 0
  ),
  3::bigint,
  'the three readers consume the current PostgREST JSON claims setting'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND pg_catalog.strpos(
        pg_catalog.pg_get_functiondef(
          procedure_record.oid
        ),
        'request.jwt.claim.sub'
      ) > 0
  ),
  3::bigint,
  'the three readers retain bounded legacy test-context compatibility'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS procedure_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid =
         procedure_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND procedure_record.proname IN (
        'current_profile_id',
        'current_user_role',
        'current_branch_id'
      )
      AND pg_catalog.strpos(
        pg_catalog.pg_get_functiondef(
          procedure_record.oid
        ),
        'auth.uid()'
      ) > 0
  ),
  0::bigint,
  'the corrected readers do not depend on auth.uid()'
);

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000350001',
  'JWT Context Test Branch 035',
  'JWT Context Test Address 035',
  false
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
VALUES
  (
    '00000000-0000-0000-0000-000000350002',
    'authenticated',
    'authenticated',
    'jwt-context-customer-035@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000350003',
    'authenticated',
    'authenticated',
    'jwt-context-admin-035@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000350004',
    'authenticated',
    'authenticated',
    'jwt-context-inactive-035@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000350005',
    'authenticated',
    'authenticated',
    'jwt-context-unprofiled-035@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  );

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000350002',
    'JWT Context Customer 035',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000350003',
    'JWT Context Branch Admin 035',
    'branch_admin',
    '00000000-0000-0000-0000-000000350001',
    true
  ),
  (
    '00000000-0000-0000-0000-000000350004',
    'JWT Context Inactive Customer 035',
    'customer',
    NULL,
    false
  );

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000350002","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000350003',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_profile_id(),
  '00000000-0000-0000-0000-000000350002'::uuid,
  'JSON claims resolve the active customer profile'
);

SELECT is(
  public.current_user_role()::text,
  'customer'::text,
  'JSON claims resolve the active customer role'
);

SELECT is(
  public.current_branch_id(),
  NULL::uuid,
  'JSON claims preserve the customer NULL branch'
);

SELECT ok(
  NOT public.is_super_admin(),
  'the JSON-claims customer is not a Super Admin'
);

SELECT ok(
  NOT public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000350001'::uuid
  ),
  'the JSON-claims customer is not a Branch Admin'
);

SELECT ok(
  NOT public.can_access_branch(
    '00000000-0000-0000-0000-000000350001'::uuid
  ),
  'the JSON-claims customer receives no administrative branch access'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000350003","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000350002',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_profile_id(),
  '00000000-0000-0000-0000-000000350003'::uuid,
  'JSON claims resolve the active Branch Admin profile'
);

SELECT is(
  public.current_user_role()::text,
  'branch_admin'::text,
  'JSON claims resolve the active Branch Admin role'
);

SELECT is(
  public.current_branch_id(),
  '00000000-0000-0000-0000-000000350001'::uuid,
  'JSON claims resolve the exact Branch Admin branch'
);

SELECT ok(
  public.is_branch_admin_for(
    '00000000-0000-0000-0000-000000350001'::uuid
  ),
  'the JSON-claims Branch Admin is recognized for the assigned branch'
);

SELECT ok(
  public.can_access_branch(
    '00000000-0000-0000-0000-000000350001'::uuid
  ),
  'the JSON-claims Branch Admin can access the assigned branch'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000350004","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_user_role()::text,
  NULL::text,
  'an inactive JSON-claims profile fails closed'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000350005","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_user_role()::text,
  NULL::text,
  'a JSON-claims subject without a SwiftPress profile fails closed'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000350003',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_user_role()::text,
  NULL::text,
  'an existing JSON claims object without sub fails closed instead of using the legacy subject'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000350002',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_user_role()::text,
  'customer'::text,
  'legacy subject fallback remains available when the JSON claims setting is absent'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '',
  true
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.current_user_role()::text,
  NULL::text,
  'missing JSON and legacy subjects fail closed'
);

RESET ROLE;

SELECT * FROM finish();

ROLLBACK;