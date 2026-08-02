BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Current Standard ETC and Tarpaulin production-window records.
--
-- Dependency-safe table order:
--   order_estimates
--
-- This migration intentionally does not:
--   - create order_status_history or later operational tables
--   - create or alter enum types
--   - insert seed data
--   - calculate Standard ETC values
--   - calculate Tarpaulin production windows
--   - read ETC baselines
--   - select queue order or apply fairness rules
--   - enforce lane and calculation-mode matching across tables
--   - delete estimates at Ready for Claiming
--   - create queue or estimate functions
--   - prevent direct estimate mutation
--   - enable Row Level Security
--   - create RLS policies
--   - create grants, revokes, or views
--
-- Protected workflow enforcement remains mandatory for:
--   - matching order_id and branch_id
--   - matching queue_lane to the trusted order
--   - deriving calculation_mode from the trusted service contract
--   - recalculating Standard estimates from Standard-lane work only
--   - keeping Tarpaulin duration out of Standard calculations
--   - producing authoritative calculation snapshots
--   - marking estimates unavailable when calculation cannot proceed
--   - recalculating estimates after Queue Resume
--   - deleting the current estimate at Ready for Claiming
--   - prohibiting direct application mutation
-- ============================================================

CREATE TABLE public.order_estimates (
  order_id uuid PRIMARY KEY,

  branch_id uuid NOT NULL,

  queue_lane public.queue_lane NOT NULL,

  calculation_mode public.estimate_mode NOT NULL,

  status public.estimate_status NOT NULL DEFAULT 'available',

  queue_wait_seconds integer NOT NULL DEFAULT 0,

  job_duration_seconds integer NOT NULL DEFAULT 0,

  earliest_ready_at timestamptz,

  latest_ready_at timestamptz,

  unavailable_reason text,

  calculation_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,

  calculated_at timestamptz NOT NULL DEFAULT now(),

  created_at timestamptz NOT NULL DEFAULT now(),

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT order_estimates_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_estimates_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_estimates_queue_wait_seconds_check
    CHECK (queue_wait_seconds >= 0),

  CONSTRAINT order_estimates_job_duration_seconds_check
    CHECK (job_duration_seconds >= 0),

  CONSTRAINT order_estimates_ready_window_check
    CHECK (latest_ready_at >= earliest_ready_at),

  CONSTRAINT order_estimates_status_fields_check
    CHECK (
      (
        status = 'available'
        AND earliest_ready_at IS NOT NULL
        AND latest_ready_at IS NOT NULL
        AND unavailable_reason IS NULL
      )
      OR
      (
        status = 'unavailable'
        AND earliest_ready_at IS NULL
        AND latest_ready_at IS NULL
        AND unavailable_reason IS NOT NULL
      )
    )
);

CREATE INDEX order_estimates_branch_lane_idx
  ON public.order_estimates (
    branch_id,
    queue_lane,
    status
  );

CREATE INDEX order_estimates_earliest_idx
  ON public.order_estimates (earliest_ready_at)
  WHERE status = 'available';

CREATE TRIGGER set_order_estimates_updated_at
BEFORE UPDATE ON public.order_estimates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;