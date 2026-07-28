BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(53);

-- ------------------------------------------------------------
-- OBJECT EXISTENCE
-- ------------------------------------------------------------

SELECT ok(
  to_regclass('public.branches') IS NOT NULL,
  'branches table exists'
);

SELECT ok(
  to_regclass('public.profiles') IS NOT NULL,
  'profiles table exists'
);

SELECT ok(
  to_regclass('public.shop_settings') IS NOT NULL,
  'shop_settings table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at trigger function exists'
);

-- ------------------------------------------------------------
-- COLUMN COUNTS
-- ------------------------------------------------------------

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'branches'
  ),
  11::bigint,
  'branches has the approved column count'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'profiles'
  ),
  7::bigint,
  'profiles has the approved column count'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'shop_settings'
  ),
  9::bigint,
  'shop_settings has the approved column count'
);

-- ------------------------------------------------------------
-- PRIMARY KEYS
-- ------------------------------------------------------------

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.branches'::regclass
      AND contype = 'p'
  ),
  'branches has a primary key'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.profiles'::regclass
      AND contype = 'p'
  ),
  'profiles has a primary key'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.shop_settings'::regclass
      AND contype = 'p'
  ),
  'shop_settings has a primary key'
);

-- ------------------------------------------------------------
-- FOREIGN KEYS
-- ------------------------------------------------------------

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'profiles_auth_user_fkey'
      AND conrelid = 'public.profiles'::regclass
      AND confrelid = 'auth.users'::regclass
      AND contype = 'f'
  ),
  'profiles.id references auth.users.id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'profiles_branch_fkey'
      AND conrelid = 'public.profiles'::regclass
      AND confrelid = 'public.branches'::regclass
      AND contype = 'f'
  ),
  'profiles.branch_id references branches.id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_queue_paused_by_fkey'
      AND conrelid = 'public.branches'::regclass
      AND confrelid = 'public.profiles'::regclass
      AND contype = 'f'
  ),
  'branches.queue_paused_by references profiles.id'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_queue_resumed_by_fkey'
      AND conrelid = 'public.branches'::regclass
      AND confrelid = 'public.profiles'::regclass
      AND contype = 'f'
  ),
  'branches.queue_resumed_by references profiles.id'
);

-- ------------------------------------------------------------
-- CHECK CONSTRAINTS
-- ------------------------------------------------------------

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_name_not_blank_check'
      AND conrelid = 'public.branches'::regclass
      AND contype = 'c'
  ),
  'branches name check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_address_not_blank_check'
      AND conrelid = 'public.branches'::regclass
      AND contype = 'c'
  ),
  'branches address check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_queue_pause_state_check'
      AND conrelid = 'public.branches'::regclass
      AND contype = 'c'
  ),
  'branches queue pause state check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'profiles_branch_admin_requires_branch_check'
      AND conrelid = 'public.profiles'::regclass
      AND contype = 'c'
  ),
  'Branch Admin branch requirement check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'profiles_customer_super_admin_no_branch_check'
      AND conrelid = 'public.profiles'::regclass
      AND contype = 'c'
  ),
  'customer and Super Admin branch prohibition check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'shop_settings_singleton_check'
      AND conrelid = 'public.shop_settings'::regclass
      AND contype = 'c'
  ),
  'shop_settings singleton check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'shop_settings_shop_name_not_blank_check'
      AND conrelid = 'public.shop_settings'::regclass
      AND contype = 'c'
  ),
  'shop_settings name check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'shop_settings_currency_php_check'
      AND conrelid = 'public.shop_settings'::regclass
      AND contype = 'c'
  ),
  'shop_settings currency check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'shop_settings_logo_storage_pair_check'
      AND conrelid = 'public.shop_settings'::regclass
      AND contype = 'c'
  ),
  'shop_settings logo Storage pair check exists'
);

-- ------------------------------------------------------------
-- INDEXES
-- ------------------------------------------------------------

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index
    WHERE indexrelid =
      to_regclass('public.branches_name_lower_uidx')
      AND indisunique
  ),
  'case-insensitive branch-name unique index exists'
);

SELECT ok(
  to_regclass('public.branches_active_idx') IS NOT NULL,
  'branches active index exists'
);

SELECT ok(
  to_regclass('public.profiles_role_idx') IS NOT NULL,
  'profiles role index exists'
);

SELECT ok(
  to_regclass('public.profiles_branch_idx') IS NOT NULL,
  'profiles branch index exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index
    WHERE indexrelid =
      to_regclass('public.one_active_super_admin_idx')
      AND indisunique
      AND indpred IS NOT NULL
  ),
  'one-active-Super-Admin partial unique index exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index
    WHERE indexrelid =
      to_regclass(
        'public.at_most_one_active_branch_admin_idx'
      )
      AND indisunique
      AND indpred IS NOT NULL
  ),
  'one-active-Branch-Admin-per-branch index exists'
);

-- ------------------------------------------------------------
-- TRIGGERS
-- ------------------------------------------------------------

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.branches'::regclass
      AND tgname = 'set_branches_updated_at'
      AND NOT tgisinternal
  ),
  'branches updated_at trigger exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.profiles'::regclass
      AND tgname = 'set_profiles_updated_at'
      AND NOT tgisinternal
  ),
  'profiles updated_at trigger exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.shop_settings'::regclass
      AND tgname = 'set_shop_settings_updated_at'
      AND NOT tgisinternal
  ),
  'shop_settings updated_at trigger exists'
);

-- ------------------------------------------------------------
-- DEFERRED SECURITY AND SEED STATUS
-- ------------------------------------------------------------

SELECT is(
  (
    SELECT count(*)
    FROM pg_class
    WHERE oid IN (
      'public.branches'::regclass,
      'public.profiles'::regclass,
      'public.shop_settings'::regclass
    )
      AND relrowsecurity
  ),
  0::bigint,
  'RLS remains disabled for the later security task'
);

SELECT is(
  (
      (SELECT count(*) FROM public.branches)
    + (SELECT count(*) FROM public.profiles)
    + (SELECT count(*) FROM public.shop_settings)
  ),
  0::bigint,
  'the migration inserts no seed rows'
);

-- ------------------------------------------------------------
-- NEGATIVE BRANCH AND SHOP SETTINGS TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.branches (name, address)
    VALUES ('   ', 'Valid address')
  $$,
  '23514',
  NULL::text,
  'blank branch names are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branches (name, address)
    VALUES ('Valid name', '   ')
  $$,
  '23514',
  NULL::text,
  'blank branch addresses are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branches (
      name,
      address,
      queue_paused
    )
    VALUES (
      'Paused without actor',
      'Valid address',
      true
    )
  $$,
  '23514',
  NULL::text,
  'paused branches require timestamp and actor'
);

SELECT throws_ok(
  $$
    INSERT INTO public.shop_settings (id)
    VALUES (2)
  $$,
  '23514',
  NULL::text,
  'shop_settings rejects IDs other than 1'
);

SELECT throws_ok(
  $$
    INSERT INTO public.shop_settings (shop_name)
    VALUES ('   ')
  $$,
  '23514',
  NULL::text,
  'shop_settings rejects a blank shop name'
);

SELECT throws_ok(
  $$
    INSERT INTO public.shop_settings (currency_code)
    VALUES ('USD')
  $$,
  '23514',
  NULL::text,
  'shop_settings accepts only PHP'
);

SELECT throws_ok(
  $$
    INSERT INTO public.shop_settings (logo_bucket)
    VALUES ('branding')
  $$,
  '23514',
  NULL::text,
  'logo bucket and object path must exist together'
);

-- ------------------------------------------------------------
-- LOCAL TEST AUTH USERS
-- These rows are rolled back at the end of this test file.
-- ------------------------------------------------------------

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
  '00000000-0000-0000-0000-000000000101',
  'authenticated',
  'authenticated',
  'swiftpress-foundation-test-1@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000000102',
  'authenticated',
  'authenticated',
  'swiftpress-foundation-test-2@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
);

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES (
  '00000000-0000-0000-0000-000000000201',
  'Foundational Test Branch',
  'Test Address'
);

-- ------------------------------------------------------------
-- PROFILE AND RELATIONSHIP TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role,
      branch_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000000101',
      'Test Customer',
      'customer',
      '00000000-0000-0000-0000-000000000201'
    )
  $$,
  '23514',
  NULL::text,
  'customers cannot be assigned to a branch'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role
    )
    VALUES (
      '00000000-0000-0000-0000-000000000101',
      'Test Branch Admin',
      'branch_admin'
    )
  $$,
  '23514',
  NULL::text,
  'Branch Admins require a branch'
);

SELECT throws_ok(
  $$
    UPDATE public.branches
    SET
      queue_paused = true,
      queue_paused_at = now(),
      queue_paused_by =
        '00000000-0000-0000-0000-000000000999'
    WHERE id =
      '00000000-0000-0000-0000-000000000201'
  $$,
  '23503',
  NULL::text,
  'queue pause actor must reference a profile'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branches (name, address)
    VALUES (
      'foundational test branch',
      'Another Address'
    )
  $$,
  '23505',
  NULL::text,
  'branch names are unique without regard to case'
);

-- ------------------------------------------------------------
-- ACTIVE SUPER ADMIN UNIQUENESS
-- ------------------------------------------------------------

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
VALUES (
  '00000000-0000-0000-0000-000000000101',
  'First Super Admin',
  'super_admin'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role
    )
    VALUES (
      '00000000-0000-0000-0000-000000000102',
      'Second Super Admin',
      'super_admin'
    )
  $$,
  '23505',
  NULL::text,
  'only one active Super Admin is allowed'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000000101';

-- ------------------------------------------------------------
-- ACTIVE BRANCH ADMIN UNIQUENESS
-- ------------------------------------------------------------

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id
)
VALUES (
  '00000000-0000-0000-0000-000000000101',
  'First Branch Admin',
  'branch_admin',
  '00000000-0000-0000-0000-000000000201'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role,
      branch_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000000102',
      'Second Branch Admin',
      'branch_admin',
      '00000000-0000-0000-0000-000000000201'
    )
  $$,
  '23505',
  NULL::text,
  'only one active Branch Admin is allowed per branch'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000000101';

-- ------------------------------------------------------------
-- POSITIVE TESTS
-- ------------------------------------------------------------

SELECT lives_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role
    )
    VALUES (
      '00000000-0000-0000-0000-000000000101',
      'Valid Customer',
      'customer'
    )
  $$,
  'a valid customer profile can be inserted'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000000101';

SELECT lives_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role,
      branch_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000000101',
      'Valid Branch Admin',
      'branch_admin',
      '00000000-0000-0000-0000-000000000201'
    )
  $$,
  'a valid Branch Admin profile can be inserted'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000000101';

SELECT lives_ok(
  $$
    INSERT INTO public.shop_settings
    DEFAULT VALUES
  $$,
  'the singleton shop settings row can be inserted'
);

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
VALUES (
  '00000000-0000-0000-0000-000000000101',
  'Queue Pause Super Admin',
  'super_admin'
);

SELECT lives_ok(
  $$
    UPDATE public.branches
    SET
      queue_paused = true,
      queue_paused_at = now(),
      queue_paused_by =
        '00000000-0000-0000-0000-000000000101'
    WHERE id =
      '00000000-0000-0000-0000-000000000201'
  $$,
  'a valid queue pause state can be stored'
);

SELECT lives_ok(
  $$
    UPDATE public.branches
    SET
      address = 'Updated Test Address',
      updated_at = '2000-01-01 00:00:00+00'
    WHERE id =
      '00000000-0000-0000-0000-000000000201'
  $$,
  'branches can be updated through the timestamp trigger'
);

SELECT ok(
  (
    SELECT
      updated_at <>
        '2000-01-01 00:00:00+00'::timestamptz
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000000201'
  ),
  'the trigger overrides a caller-supplied stale timestamp'
);

SELECT * FROM finish();

ROLLBACK;