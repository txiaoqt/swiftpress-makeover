BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Per-branch inventory stock balances.
--
-- Dependency-safe application-table position:
--   38. branch_inventory
--
-- This migration intentionally does not:
--   - create inventory_usage_rules or inventory_transactions
--   - create or alter enum types
--   - create stock initialization functions
--   - create inventory calculation, restock, adjustment,
--     release-deduction, or transaction-ledger workflows
--   - create lifecycle or direct-mutation protection triggers
--   - enable Row Level Security
--   - create RLS policies, grants, revokes, views, or reports
--   - create permanent low-stock alert storage
--   - insert seed or fixture data
--
-- The basic updated_at trigger is included because the
-- approved implementation sequence requires structural tables,
-- constraints, indexes, and required basic timestamp triggers
-- to be implemented together.
--
-- Later approved phases remain responsible for:
--   - branch and inventory-item balance initialization
--   - protected stock-changing functions
--   - row locking and idempotent inventory operations
--   - atomic balance and inventory-transaction reconciliation
--   - branch-scoped authorization and RLS
-- ============================================================

CREATE TABLE public.branch_inventory (
  branch_id uuid NOT NULL,

  inventory_item_id uuid NOT NULL,

  quantity_on_hand numeric(14,4)
    NOT NULL DEFAULT 0.0000,

  minimum_threshold numeric(14,4) NOT NULL,

  created_at timestamptz NOT NULL DEFAULT now(),

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT branch_inventory_pkey
    PRIMARY KEY (
      branch_id,
      inventory_item_id
    ),

  CONSTRAINT branch_inventory_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT branch_inventory_inventory_item_fkey
    FOREIGN KEY (inventory_item_id)
    REFERENCES public.inventory_items(id)
    ON DELETE RESTRICT,

  CONSTRAINT branch_inventory_quantity_on_hand_check
    CHECK (quantity_on_hand >= 0),

  CONSTRAINT branch_inventory_minimum_threshold_check
    CHECK (minimum_threshold >= 0)
);

CREATE INDEX branch_inventory_branch_idx
  ON public.branch_inventory (branch_id);

CREATE INDEX branch_inventory_low_stock_idx
  ON public.branch_inventory (branch_id)
  WHERE quantity_on_hand <= minimum_threshold;

CREATE TRIGGER set_branch_inventory_updated_at
BEFORE UPDATE ON public.branch_inventory
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;
