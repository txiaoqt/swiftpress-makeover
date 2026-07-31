BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Selected Tarpaulin add-ons and operational snapshots.
--
-- Dependency-safe table order:
--   submission_tarpaulin_addons
--
-- This migration intentionally does not:
--   - create file-analysis or cost-item tables
--   - create or alter enum types
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create ACC, ETC, validation, lifecycle, locking, or
--     immutability functions or triggers
--
-- Protected workflow validation remains mandatory for:
--   - Tarpaulin service eligibility
--   - registered-only ordering
--   - existence of matching Tarpaulin details
--   - active add-on and active-rate availability
--   - exclusive eyelet-mode selection
--   - authoritative selected-unit calculation
--   - authoritative snapshot copying
--   - locked-submission immutability
-- ============================================================

CREATE TABLE public.submission_tarpaulin_addons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  submission_id uuid NOT NULL,
  addon_code text NOT NULL,

  selected_units numeric(14,4)
    NOT NULL DEFAULT 1.0000,

  display_name_snapshot text NOT NULL,

  charging_basis_snapshot
    public.tarpaulin_addon_charging_basis NOT NULL,

  minimum_extra_seconds_snapshot integer
    NOT NULL DEFAULT 0,

  maximum_extra_seconds_snapshot integer
    NOT NULL DEFAULT 0,

  is_provisional_snapshot boolean
    NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT submission_tarpaulin_addons_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_tarpaulin_addons_addon_fkey
    FOREIGN KEY (addon_code)
    REFERENCES public.tarpaulin_addon_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT submission_tarpaulin_addons_submission_addon_key
    UNIQUE (submission_id, addon_code),

  CONSTRAINT submission_tarpaulin_addons_selected_units_check
    CHECK (selected_units > 0),

  CONSTRAINT submission_tarpaulin_addons_duration_range_check
    CHECK (
      maximum_extra_seconds_snapshot
      >= minimum_extra_seconds_snapshot
    )
);

CREATE TRIGGER set_submission_tarpaulin_addons_updated_at
BEFORE UPDATE ON public.submission_tarpaulin_addons
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;