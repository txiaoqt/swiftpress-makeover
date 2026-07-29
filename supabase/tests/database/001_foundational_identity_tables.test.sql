BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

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

-- ============================================================
-- COLUMN COUNTS
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'branches'
), 11::bigint, 'branches has the approved column count');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'profiles'
), 7::bigint, 'profiles has the approved column count');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'shop_settings'
), 9::bigint, 'shop_settings has the approved column count');

-- ============================================================
-- PRIMARY KEYS
-- ============================================================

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

-- ============================================================
-- FOREIGN KEYS
-- ============================================================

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

-- ============================================================
-- CHECK CONSTRAINTS
-- ============================================================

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
    WHERE conname =
      'profiles_branch_admin_requires_branch_check'
      AND conrelid = 'public.profiles'::regclass
      AND contype = 'c'
  ),
  'Branch Admin branch requirement check exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname =
      'profiles_customer_super_admin_no_branch_check'
      AND conrelid = 'public.profiles'::regclass
      AND contype = 'c'
  ),
  'customer and Super Admin branch prohibition exists'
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
    WHERE conname =
      'shop_settings_shop_name_not_blank_check'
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
    WHERE conname =
      'shop_settings_logo_storage_pair_check'
      AND conrelid = 'public.shop_settings'::regclass
      AND contype = 'c'
  ),
  'shop_settings logo Storage pair check exists'
);

-- ============================================================
-- INDEXES
-- ============================================================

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
  'one-active-Super-Admin partial index exists'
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

-- ============================================================
-- TRIGGERS
-- ============================================================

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

-- ============================================================
-- NEGATIVE BRANCH TESTS
-- ============================================================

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

-- ============================================================
-- SEED-COMPATIBLE SHOP SETTINGS
-- ============================================================

INSERT INTO public.shop_settings (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.shop_settings
  WHERE id = 1
    AND trim(shop_name) <> ''
    AND currency_code = 'PHP'
    AND (
      (
        logo_bucket IS NULL
        AND logo_object_path IS NULL
      )
      OR
      (
        logo_bucket IS NOT NULL
        AND logo_object_path IS NOT NULL
      )
    )
), 1::bigint,
  'shop_settings singleton matches its structural contract'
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
    UPDATE public.shop_settings
    SET shop_name = '   '
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'shop_settings rejects a blank shop name'
);

SELECT throws_ok(
  $$
    UPDATE public.shop_settings
    SET currency_code = 'USD'
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'shop_settings accepts only PHP'
);

SELECT throws_ok(
  $$
    UPDATE public.shop_settings
    SET
      logo_bucket = 'branding',
      logo_object_path = NULL
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'logo bucket and object path must exist together'
);

-- ============================================================
-- TEST AUTH USERS
-- ============================================================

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
  '00000000-0000-0000-0000-000000010101',
  'authenticated',
  'authenticated',
  'swiftpress-foundation-test-101@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
),
(
  '00000000-0000-0000-0000-000000010102',
  'authenticated',
  'authenticated',
  'swiftpress-foundation-test-102@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM auth.users
  WHERE
    (
      id =
        '00000000-0000-0000-0000-000000010101'
      AND email =
        'swiftpress-foundation-test-101@example.invalid'
      AND aud = 'authenticated'
      AND role = 'authenticated'
    )
    OR
    (
      id =
        '00000000-0000-0000-0000-000000010102'
      AND email =
        'swiftpress-foundation-test-102@example.invalid'
      AND aud = 'authenticated'
      AND role = 'authenticated'
    )
), 2::bigint, 'test auth users match their contracts');

DELETE FROM public.profiles
WHERE id IN (
  '00000000-0000-0000-0000-000000010101',
  '00000000-0000-0000-0000-000000010102'
);

-- ============================================================
-- TEST BRANCH
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES (
  '00000000-0000-0000-0000-000000010201',
  'Foundational Regression Branch 001',
  'Foundational Regression Address 001'
)
ON CONFLICT (id) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.branches
  WHERE id =
    '00000000-0000-0000-0000-000000010201'
    AND name = 'Foundational Regression Branch 001'
    AND address =
      'Foundational Regression Address 001'
), 1::bigint, 'test branch matches its contract');

-- ============================================================
-- PROFILE AND RELATIONSHIP TESTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role,
      branch_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000010101',
      'Test Customer',
      'customer',
      '00000000-0000-0000-0000-000000010201'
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
      '00000000-0000-0000-0000-000000010101',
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
        '00000000-0000-0000-0000-000000010999'
    WHERE id =
      '00000000-0000-0000-0000-000000010201'
  $$,
  '23503',
  NULL::text,
  'queue pause actor must reference a profile'
);

SELECT throws_ok(
  $$
    INSERT INTO public.branches (name, address)
    VALUES (
      'foundational regression branch 001',
      'Another Test Address'
    )
  $$,
  '23505',
  NULL::text,
  'branch names are unique without regard to case'
);

-- ============================================================
-- ACTIVE SUPER ADMIN UNIQUENESS
-- ============================================================

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
SELECT
  '00000000-0000-0000-0000-000000010101',
  'Test Active Super Admin 001',
  'super_admin'
WHERE NOT EXISTS (
  SELECT 1
  FROM public.profiles
  WHERE role = 'super_admin'
    AND is_active = true
);

SELECT is((
  SELECT count(*)
  FROM public.profiles
  WHERE role = 'super_admin'
    AND is_active = true
), 1::bigint,
  'one active Super Admin is available for testing'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role
    )
    VALUES (
      '00000000-0000-0000-0000-000000010102',
      'Second Active Super Admin 001',
      'super_admin'
    )
  $$,
  '23505',
  NULL::text,
  'only one active Super Admin is allowed'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000010101';

-- ============================================================
-- ACTIVE BRANCH ADMIN UNIQUENESS
-- ============================================================

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id
)
VALUES (
  '00000000-0000-0000-0000-000000010101',
  'First Test Branch Admin 001',
  'branch_admin',
  '00000000-0000-0000-0000-000000010201'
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
      '00000000-0000-0000-0000-000000010102',
      'Second Test Branch Admin 001',
      'branch_admin',
      '00000000-0000-0000-0000-000000010201'
    )
  $$,
  '23505',
  NULL::text,
  'only one active Branch Admin is allowed per branch'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000010101';

-- ============================================================
-- POSITIVE PROFILE TESTS
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role
    )
    VALUES (
      '00000000-0000-0000-0000-000000010101',
      'Valid Test Customer 001',
      'customer'
    )
  $$,
  'a valid customer profile can be inserted'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000010101';

SELECT lives_ok(
  $$
    INSERT INTO public.profiles (
      id,
      full_name,
      role,
      branch_id
    )
    VALUES (
      '00000000-0000-0000-0000-000000010101',
      'Valid Test Branch Admin 001',
      'branch_admin',
      '00000000-0000-0000-0000-000000010201'
    )
  $$,
  'a valid Branch Admin profile can be inserted'
);

DELETE FROM public.profiles
WHERE id =
  '00000000-0000-0000-0000-000000010101';

SELECT lives_ok(
  $$
    UPDATE public.shop_settings
    SET tagline = 'Regression Test Tagline 001'
    WHERE id = 1
  $$,
  'the singleton shop settings row can be updated'
);

-- ============================================================
-- VALID QUEUE PAUSE AND UPDATED_AT BEHAVIOR
-- ============================================================

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
SELECT
  '00000000-0000-0000-0000-000000010101',
  'Queue Pause Test Super Admin 001',
  'super_admin'
WHERE NOT EXISTS (
  SELECT 1
  FROM public.profiles
  WHERE role = 'super_admin'
    AND is_active = true
);

SELECT lives_ok(
  $$
    UPDATE public.branches
    SET
      queue_paused = true,
      queue_paused_at = now(),
      queue_paused_by = (
        SELECT id
        FROM public.profiles
        WHERE role = 'super_admin'
          AND is_active = true
        ORDER BY created_at, id
        LIMIT 1
      )
    WHERE id =
      '00000000-0000-0000-0000-000000010201'
  $$,
  'a valid queue pause state can be stored'
);

SELECT lives_ok(
  $$
    UPDATE public.branches
    SET
      address = 'Updated Regression Address 001',
      updated_at = '2000-01-01 00:00:00+00'
    WHERE id =
      '00000000-0000-0000-0000-000000010201'
  $$,
  'branches can be updated through the timestamp trigger'
);

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000010201'
  ),
  'the trigger overrides a stale supplied timestamp'
);

SELECT * FROM finish();

ROLLBACK;