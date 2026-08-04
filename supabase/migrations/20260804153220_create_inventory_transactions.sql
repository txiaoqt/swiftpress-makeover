BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Inventory movement ledger structural foundation.
--
-- Dependency-safe application-table position:
--   40. inventory_transactions
--
-- This migration intentionally creates only the approved
-- structural table contract, row-local constraints, and indexes.
--
-- It intentionally does not:
--   - create or alter enum types
--   - calculate inventory usage
--   - update public.branch_inventory
--   - implement release-time inventory deduction
--   - implement restock or adjustment functions
--   - implement row locking or balance-ledger reconciliation
--   - implement cross-table branch/order/release validation
--   - implement actor authorization
--   - create append-only or direct-write-protection functions
--   - create append-only or direct-write-protection triggers
--   - enable Row Level Security
--   - create RLS policies, grants, or revokes
--   - create public-safe or reporting views
--   - insert seed or fixture data
--
-- Later approved phases remain responsible for protected stock-
-- changing functions, cross-table validation, append-only and
-- direct-write protection, RLS, policies, privileges, and views.
-- ============================================================

CREATE TABLE public.inventory_transactions (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,

  branch_id uuid NOT NULL,

  inventory_item_id uuid NOT NULL,

  order_id uuid,

  release_record_id bigint,

  transaction_type public.inventory_transaction_type NOT NULL,

  quantity_delta numeric(14,4) NOT NULL,

  quantity_before numeric(14,4) NOT NULL,

  quantity_after numeric(14,4) NOT NULL,

  performed_by uuid,

  idempotency_key text NOT NULL,

  reason text,

  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,

  created_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT inventory_transactions_pkey
    PRIMARY KEY (id),

  CONSTRAINT inventory_transactions_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_transactions_inventory_item_fkey
    FOREIGN KEY (inventory_item_id)
    REFERENCES public.inventory_items(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_transactions_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_transactions_release_record_fkey
    FOREIGN KEY (release_record_id)
    REFERENCES public.release_records(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_transactions_performed_by_fkey
    FOREIGN KEY (performed_by)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT inventory_transactions_idempotency_key_key
    UNIQUE (idempotency_key),

  CONSTRAINT inventory_transactions_quantity_delta_check
    CHECK (quantity_delta <> 0),

  CONSTRAINT inventory_transactions_quantity_before_check
    CHECK (quantity_before >= 0),

  CONSTRAINT inventory_transactions_quantity_after_check
    CHECK (quantity_after >= 0),

  CONSTRAINT inventory_transactions_quantity_balance_check
    CHECK (
      quantity_after = quantity_before + quantity_delta
    ),

  CONSTRAINT inventory_transactions_type_rules_check
    CHECK (
      (
        transaction_type = 'automatic_deduction'
        AND quantity_delta < 0
        AND order_id IS NOT NULL
        AND release_record_id IS NOT NULL
      )
      OR
      (
        transaction_type = 'manual_restock'
        AND quantity_delta > 0
        AND performed_by IS NOT NULL
      )
      OR
      (
        transaction_type = 'manual_adjustment'
        AND performed_by IS NOT NULL
      )
    )
);

CREATE INDEX inventory_transactions_branch_created_idx
  ON public.inventory_transactions (
    branch_id,
    created_at DESC
  );

CREATE INDEX inventory_transactions_item_created_idx
  ON public.inventory_transactions (
    inventory_item_id,
    created_at DESC
  );

CREATE INDEX inventory_transactions_order_idx
  ON public.inventory_transactions (order_id);

COMMIT;
