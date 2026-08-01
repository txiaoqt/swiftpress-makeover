BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Active and historical queue-entry records.
--
-- Dependency-safe table order:
--   queue_entries
--
-- This migration intentionally does not:
--   - create order_estimates or later operational tables
--   - create or alter enum types
--   - insert seed data
--   - calculate or normalize queue positions
--   - enforce Confirmed-order state across tables
--   - enforce branch or lane consistency across tables
--   - implement walk-in scheduling priority or fairness logic
--   - create queue or estimate functions
--   - prevent direct queue mutation
--   - enable Row Level Security
--   - create RLS policies
--   - create grants, revokes, or views
--
-- Protected workflow enforcement remains mandatory for:
--   - enqueueing only Confirmed orders
--   - matching branch_id to the order
--   - matching queue_lane to the order
--   - assigning positions under row locks
--   - preserving separate Standard and Tarpaulin lanes
--   - selecting only the next eligible order
--   - removing active entries when Processing begins
--   - normalizing positions within the affected lane
--   - recalculating only affected estimates
--   - prohibiting direct client queue mutation
-- ============================================================

CREATE TABLE public.queue_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  order_id uuid NOT NULL,

  branch_id uuid NOT NULL,

  queue_lane public.queue_lane NOT NULL,

  position integer NOT NULL,

  enqueued_at timestamptz NOT NULL DEFAULT now(),

  removed_at timestamptz,

  removal_reason text,

  created_at timestamptz NOT NULL DEFAULT now(),

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT queue_entries_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT queue_entries_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT queue_entries_order_id_key
    UNIQUE (order_id),

  CONSTRAINT queue_entries_position_check
    CHECK (position > 0)
);

CREATE UNIQUE INDEX queue_active_branch_lane_position_uidx
  ON public.queue_entries (
    branch_id,
    queue_lane,
    position
  )
  WHERE removed_at IS NULL;

CREATE INDEX queue_entries_branch_lane_active_idx
  ON public.queue_entries (
    branch_id,
    queue_lane,
    position
  )
  WHERE removed_at IS NULL;

CREATE TRIGGER set_queue_entries_updated_at
BEFORE UPDATE ON public.queue_entries
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;