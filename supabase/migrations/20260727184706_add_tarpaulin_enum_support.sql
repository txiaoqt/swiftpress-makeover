-- ============================================================
-- SwiftPress
-- Additional enum support for Tarpaulin Printing,
-- separate queue lanes, production-window estimates,
-- and Tarpaulin inventory consumption.
--
-- Do not create application tables in this migration.
-- ============================================================

-- ------------------------------------------------------------
-- New enum types
-- ------------------------------------------------------------

CREATE TYPE public.queue_lane AS ENUM (
  'standard',
  'tarpaulin'
);

CREATE TYPE public.estimate_mode AS ENUM (
  'queue_based',
  'production_window'
);

CREATE TYPE public.coverage_trigger AS ENUM (
  'minimum_text',
  'graphic_presence',
  'percentage_range'
);

CREATE TYPE public.tarpaulin_addon_charging_basis AS ENUM (
  'included_in_base',
  'per_submission',
  'per_piece',
  'per_eyelet',
  'per_linear_foot'
);

CREATE TYPE public.day_basis AS ENUM (
  'calendar_days',
  'business_days'
);

CREATE TYPE public.status_change_actor AS ENUM (
  'system',
  'customer',
  'admin',
  'payment_gateway'
);

-- ------------------------------------------------------------
-- Additional cost-item values
-- ------------------------------------------------------------

ALTER TYPE public.cost_item_type
  ADD VALUE IF NOT EXISTS 'tarpaulin_print';

ALTER TYPE public.cost_item_type
  ADD VALUE IF NOT EXISTS 'tarpaulin_eyelets';

ALTER TYPE public.cost_item_type
  ADD VALUE IF NOT EXISTS 'tarpaulin_hemming';

ALTER TYPE public.cost_item_type
  ADD VALUE IF NOT EXISTS 'tarpaulin_layout_design';

-- ------------------------------------------------------------
-- Production-window ETC support
-- ------------------------------------------------------------

ALTER TYPE public.etc_baseline_type
  ADD VALUE IF NOT EXISTS 'production_window';

-- ------------------------------------------------------------
-- Additional inventory units
-- ------------------------------------------------------------

ALTER TYPE public.inventory_unit
  ADD VALUE IF NOT EXISTS 'square_foot';

ALTER TYPE public.inventory_unit
  ADD VALUE IF NOT EXISTS 'linear_foot';

ALTER TYPE public.inventory_unit
  ADD VALUE IF NOT EXISTS 'milliliter';

ALTER TYPE public.inventory_unit
  ADD VALUE IF NOT EXISTS 'roll';

-- ------------------------------------------------------------
-- Additional inventory consumption bases
-- ------------------------------------------------------------

ALTER TYPE public.inventory_consumption_basis
  ADD VALUE IF NOT EXISTS 'per_square_foot';

ALTER TYPE public.inventory_consumption_basis
  ADD VALUE IF NOT EXISTS 'per_linear_foot';

ALTER TYPE public.inventory_consumption_basis
  ADD VALUE IF NOT EXISTS 'per_eyelet';