BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Append-only order-status audit records.
--
-- Dependency-safe table order:
--   order_status_history
--
-- This migration intentionally does not:
--   - create claim_tokens or later operational tables
--   - create or alter enum types
--   - insert seed data
--   - change an order's status
--   - validate the previous history state
--   - validate the current order state
--   - validate actor authorization
--   - create payment, queue, estimate, ready, or release functions
--   - create prevent_update_delete()
--   - create append-only or direct-write protection triggers
--   - enable Row Level Security
--   - create RLS policies
--   - create grants, revokes, or views
--
-- Protected workflow enforcement remains mandatory for:
--   - inserting the initial status-history record
--   - matching from_status to the preceding order state
--   - matching to_status to the approved forward lifecycle
--   - changing the order and writing history atomically
--   - validating customer and administrator actors
--   - requiring changed_by for identified human actors
--   - requiring changed_by to be null for system and gateway actors
--   - preventing direct application inserts
--   - rejecting all updates and deletes
-- ============================================================

CREATE TABLE public.order_status_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  order_id uuid NOT NULL,

  from_status public.order_status,

  to_status public.order_status NOT NULL,

  actor_type public.status_change_actor NOT NULL,

  changed_by uuid,

  reason text,

  changed_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT order_status_history_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_status_history_changed_by_fkey
    FOREIGN KEY (changed_by)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT
);

CREATE INDEX order_status_history_order_changed_idx
  ON public.order_status_history (
    order_id,
    changed_at
  );

COMMIT;