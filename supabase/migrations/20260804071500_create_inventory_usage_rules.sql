BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Global inventory-consumption configuration rules.
--
-- Dependency-safe application-table position:
--   39. inventory_usage_rules
--
-- This migration intentionally does not:
--   - create inventory_transactions
--   - create or alter enum types
--   - implement service-family selector validation
--   - implement parent/service compatibility validation
--   - implement active-parent validation
--   - create inventory-calculation or stock-changing functions
--   - create lifecycle, approval, or direct-write protection
--   - enable Row Level Security
--   - create policies, grants, revokes, views, reports, or seed data
--
-- The corrected active-selector unique index follows Physical
-- Database Schema Design Version 3.2. Explicit enum-null flags
-- preserve the distinction between NULL and the typed fallback
-- enum labels without using non-immutable enum-to-text casts.
--
-- Selector-family compatibility and irrelevant-selector null
-- enforcement remain mandatory final requirements. They are
-- deferred to the later protected validation-function/trigger
-- phase because the approved design has no complete row-local
-- selector truth table.
-- ============================================================

CREATE TABLE public.inventory_usage_rules (
  id uuid NOT NULL DEFAULT gen_random_uuid(),

  service_code text NOT NULL,

  inventory_item_id uuid NOT NULL,

  paper_size public.paper_size,

  coverage_tier_id uuid,

  photo_option_id uuid,

  photo_material public.photo_material,

  finishing_code text,

  tarpaulin_material_id uuid,

  tarpaulin_addon_code text,

  consumption_basis public.inventory_consumption_basis NOT NULL,

  quantity_per_unit numeric(14,4)
    NOT NULL DEFAULT 1.0000,

  formula_parameters jsonb
    NOT NULL DEFAULT '{}'::jsonb,

  is_active boolean NOT NULL DEFAULT true,

  is_provisional boolean NOT NULL DEFAULT true,

  created_at timestamptz NOT NULL DEFAULT now(),

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT inventory_usage_rules_pkey
    PRIMARY KEY (id),

  CONSTRAINT inventory_usage_rules_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_inventory_item_fkey
    FOREIGN KEY (inventory_item_id)
    REFERENCES public.inventory_items(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_coverage_tier_fkey
    FOREIGN KEY (coverage_tier_id)
    REFERENCES public.coverage_tiers(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_photo_option_fkey
    FOREIGN KEY (photo_option_id)
    REFERENCES public.photo_print_options(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_finishing_fkey
    FOREIGN KEY (finishing_code)
    REFERENCES public.finishing_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_tarpaulin_material_fkey
    FOREIGN KEY (tarpaulin_material_id)
    REFERENCES public.tarpaulin_materials(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_tarpaulin_addon_fkey
    FOREIGN KEY (tarpaulin_addon_code)
    REFERENCES public.tarpaulin_addon_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_usage_rules_quantity_per_unit_check
    CHECK (quantity_per_unit > 0)
);

CREATE UNIQUE INDEX inventory_usage_rules_active_selector_uidx
  ON public.inventory_usage_rules (
    service_code,
    inventory_item_id,
    (paper_size IS NULL),
    COALESCE(
      paper_size,
      'short'::public.paper_size
    ),
    COALESCE(
      coverage_tier_id,
      '00000000-0000-0000-0000-000000000000'::uuid
    ),
    COALESCE(
      photo_option_id,
      '00000000-0000-0000-0000-000000000000'::uuid
    ),
    (photo_material IS NULL),
    COALESCE(
      photo_material,
      'glossy'::public.photo_material
    ),
    COALESCE(finishing_code, ''),
    COALESCE(
      tarpaulin_material_id,
      '00000000-0000-0000-0000-000000000000'::uuid
    ),
    COALESCE(tarpaulin_addon_code, ''),
    consumption_basis
  )
  WHERE is_active = true;

CREATE INDEX inventory_usage_rules_service_idx
  ON public.inventory_usage_rules (
    service_code,
    is_active
  );

CREATE INDEX inventory_usage_rules_item_idx
  ON public.inventory_usage_rules (
    inventory_item_id,
    is_active
  );

CREATE TRIGGER set_inventory_usage_rules_updated_at
BEFORE UPDATE ON public.inventory_usage_rules
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;
