BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Foundational identity and organization tables
--
-- Approved table creation order:
--   1. branches
--   2. profiles
--   3. shop_settings
--
-- This migration intentionally does not:
--   - enable RLS
--   - create RLS policies
--   - create seed data
--   - create protected administrative workflow functions
-- ============================================================

-- ------------------------------------------------------------
-- REUSABLE UPDATED_AT TRIGGER FUNCTION
-- ------------------------------------------------------------

CREATE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

-- ------------------------------------------------------------
-- TABLE 1 IN DEPENDENCY ORDER: BRANCHES
-- ------------------------------------------------------------

CREATE TABLE public.branches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  name text NOT NULL,
  address text NOT NULL,

  is_active boolean NOT NULL DEFAULT false,

  queue_paused boolean NOT NULL DEFAULT false,
  queue_paused_at timestamptz,
  queue_paused_by uuid,

  queue_resumed_at timestamptz,
  queue_resumed_by uuid,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT branches_name_not_blank_check
    CHECK (trim(name) <> ''),

  CONSTRAINT branches_address_not_blank_check
    CHECK (trim(address) <> ''),

  CONSTRAINT branches_queue_pause_state_check
    CHECK (
      queue_paused = false
      OR (
        queue_paused_at IS NOT NULL
        AND queue_paused_by IS NOT NULL
      )
    )
);

-- ------------------------------------------------------------
-- TABLE 2 IN DEPENDENCY ORDER: PROFILES
-- ------------------------------------------------------------

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY,

  full_name text NOT NULL,

  role public.user_role NOT NULL
    DEFAULT 'customer'::public.user_role,

  branch_id uuid,

  is_active boolean NOT NULL DEFAULT true,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT profiles_auth_user_fkey
    FOREIGN KEY (id)
    REFERENCES auth.users(id)
    ON DELETE RESTRICT,

  CONSTRAINT profiles_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT profiles_full_name_not_blank_check
    CHECK (trim(full_name) <> ''),

  CONSTRAINT profiles_branch_admin_requires_branch_check
    CHECK (
      role <> 'branch_admin'::public.user_role
      OR branch_id IS NOT NULL
    ),

  CONSTRAINT profiles_customer_super_admin_no_branch_check
    CHECK (
      role NOT IN (
        'customer'::public.user_role,
        'super_admin'::public.user_role
      )
      OR branch_id IS NULL
    )
);

-- ------------------------------------------------------------
-- DEFERRED BRANCH ACTOR FOREIGN KEYS
-- profiles must exist before these constraints can be created.
-- ------------------------------------------------------------

ALTER TABLE public.branches
  ADD CONSTRAINT branches_queue_paused_by_fkey
  FOREIGN KEY (queue_paused_by)
  REFERENCES public.profiles(id)
  ON DELETE RESTRICT;

ALTER TABLE public.branches
  ADD CONSTRAINT branches_queue_resumed_by_fkey
  FOREIGN KEY (queue_resumed_by)
  REFERENCES public.profiles(id)
  ON DELETE RESTRICT;

-- ------------------------------------------------------------
-- TABLE 3 IN DEPENDENCY ORDER: SHOP_SETTINGS
-- ------------------------------------------------------------

CREATE TABLE public.shop_settings (
  id smallint PRIMARY KEY DEFAULT 1,

  shop_name text NOT NULL DEFAULT 'SwiftPress',
  tagline text,

  logo_bucket text,
  logo_object_path text,

  show_pricing boolean NOT NULL DEFAULT true,

  currency_code text NOT NULL DEFAULT 'PHP',

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT shop_settings_singleton_check
    CHECK (id = 1),

  CONSTRAINT shop_settings_shop_name_not_blank_check
    CHECK (trim(shop_name) <> ''),

  CONSTRAINT shop_settings_currency_php_check
    CHECK (currency_code = 'PHP'),

  CONSTRAINT shop_settings_logo_storage_pair_check
    CHECK (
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
);

-- ------------------------------------------------------------
-- FOUNDATIONAL INDEXES
-- ------------------------------------------------------------

CREATE UNIQUE INDEX branches_name_lower_uidx
  ON public.branches (lower(name));

CREATE INDEX branches_active_idx
  ON public.branches (is_active);

CREATE INDEX profiles_role_idx
  ON public.profiles (role);

CREATE INDEX profiles_branch_idx
  ON public.profiles (branch_id);

CREATE UNIQUE INDEX one_active_super_admin_idx
  ON public.profiles (role)
  WHERE role = 'super_admin'::public.user_role
    AND is_active = true;

CREATE UNIQUE INDEX at_most_one_active_branch_admin_idx
  ON public.profiles (branch_id)
  WHERE role = 'branch_admin'::public.user_role
    AND is_active = true;

-- ------------------------------------------------------------
-- UPDATED_AT TRIGGERS
-- ------------------------------------------------------------

CREATE TRIGGER set_branches_updated_at
BEFORE UPDATE ON public.branches
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_profiles_updated_at
BEFORE UPDATE ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_shop_settings_updated_at
BEFORE UPDATE ON public.shop_settings
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;