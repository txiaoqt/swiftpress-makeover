BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Finalized Orders table.
--
-- Dependency-safe table order:
--   orders
--
-- This migration intentionally does not:
--   - create order_files or any operational child table
--   - create or alter enum types
--   - insert seed data
--   - create order references through a function
--   - create payment or submission-conversion functions
--   - create queue, estimate, history, or notification rows
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create lifecycle-validation or immutability triggers
--
-- Structural CHECK constraints validate a row's current state.
-- Later protected functions must validate how the row enters or
-- changes that state.
--
-- The representation of an unpaid Pending walk-in order after
-- its payment window expires remains an explicit deferred
-- architecture decision. This migration does not add a status,
-- deadline column, expiration column, or cancellation state.
-- ============================================================

CREATE TABLE public.orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  order_reference text NOT NULL,

  submission_id uuid NOT NULL,

  branch_id uuid NOT NULL,

  customer_id uuid,
  guest_session_id uuid,

  service_code text NOT NULL,

  order_type public.order_type NOT NULL,

  status public.order_status NOT NULL,

  queue_lane public.queue_lane NOT NULL,

  quantity integer NOT NULL DEFAULT 1,

  paper_size public.paper_size,

  total_pages integer,

  total_amount numeric(12,2) NOT NULL,

  uses_provisional_configuration boolean
    NOT NULL DEFAULT false,

  customer_display_name_snapshot text
    NOT NULL DEFAULT 'Walk-in Customer',

  service_display_name_snapshot text NOT NULL,

  pricing_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,

  created_at timestamptz NOT NULL DEFAULT now(),

  confirmed_at timestamptz,
  processing_started_at timestamptz,
  ready_at timestamptz,
  completed_at timestamptz,

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT orders_order_reference_key
    UNIQUE (order_reference),

  CONSTRAINT orders_submission_id_key
    UNIQUE (submission_id),

  CONSTRAINT orders_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT orders_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT orders_customer_fkey
    FOREIGN KEY (customer_id)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT orders_guest_session_fkey
    FOREIGN KEY (guest_session_id)
    REFERENCES public.guest_sessions(id)
    ON DELETE RESTRICT,

  CONSTRAINT orders_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT orders_reference_not_blank_check
    CHECK (trim(order_reference) <> ''),

  CONSTRAINT orders_ownership_check
    CHECK (
      (
        order_type = 'registered'::public.order_type
        AND customer_id IS NOT NULL
        AND guest_session_id IS NULL
      )
      OR
      (
        order_type = 'walk_in'::public.order_type
        AND guest_session_id IS NOT NULL
        AND customer_id IS NULL
      )
    ),

  CONSTRAINT orders_registered_pending_check
    CHECK (
      order_type <> 'registered'::public.order_type
      OR status <> 'pending'::public.order_status
    ),

  CONSTRAINT orders_walk_in_service_check
    CHECK (
      order_type <> 'walk_in'::public.order_type
      OR service_code <> 'tarpaulin_printing'
    ),

  CONSTRAINT orders_service_queue_lane_check
    CHECK (
      (
        service_code = 'tarpaulin_printing'
        AND queue_lane = 'tarpaulin'::public.queue_lane
      )
      OR
      (
        service_code <> 'tarpaulin_printing'
        AND queue_lane = 'standard'::public.queue_lane
      )
    ),

  CONSTRAINT orders_quantity_check
    CHECK (quantity > 0),

  CONSTRAINT orders_total_pages_check
    CHECK (
      total_pages IS NULL
      OR total_pages > 0
    ),

  CONSTRAINT orders_total_amount_check
    CHECK (total_amount > 0),

  CONSTRAINT orders_customer_display_name_not_blank_check
    CHECK (
      trim(customer_display_name_snapshot) <> ''
    ),

  CONSTRAINT orders_service_display_name_not_blank_check
    CHECK (
      trim(service_display_name_snapshot) <> ''
    ),

  CONSTRAINT orders_pricing_snapshot_object_check
    CHECK (
      jsonb_typeof(pricing_snapshot) = 'object'
    ),

  CONSTRAINT orders_status_timestamp_matrix_check
    CHECK (
      (
        status = 'pending'::public.order_status
        AND confirmed_at IS NULL
        AND processing_started_at IS NULL
        AND ready_at IS NULL
        AND completed_at IS NULL
      )
      OR
      (
        status = 'confirmed'::public.order_status
        AND confirmed_at IS NOT NULL
        AND processing_started_at IS NULL
        AND ready_at IS NULL
        AND completed_at IS NULL
      )
      OR
      (
        status = 'processing'::public.order_status
        AND confirmed_at IS NOT NULL
        AND processing_started_at IS NOT NULL
        AND ready_at IS NULL
        AND completed_at IS NULL
      )
      OR
      (
        status = 'ready_for_claiming'::public.order_status
        AND confirmed_at IS NOT NULL
        AND processing_started_at IS NOT NULL
        AND ready_at IS NOT NULL
        AND completed_at IS NULL
      )
      OR
      (
        status = 'completed'::public.order_status
        AND confirmed_at IS NOT NULL
        AND processing_started_at IS NOT NULL
        AND ready_at IS NOT NULL
        AND completed_at IS NOT NULL
      )
    ),

  CONSTRAINT orders_confirmed_at_chronology_check
    CHECK (
      confirmed_at IS NULL
      OR confirmed_at >= created_at
    ),

  CONSTRAINT orders_processing_started_at_chronology_check
    CHECK (
      processing_started_at IS NULL
      OR
      (
        confirmed_at IS NOT NULL
        AND processing_started_at >= confirmed_at
      )
    ),

  CONSTRAINT orders_ready_at_chronology_check
    CHECK (
      ready_at IS NULL
      OR
      (
        processing_started_at IS NOT NULL
        AND ready_at >= processing_started_at
      )
    ),

  CONSTRAINT orders_completed_at_chronology_check
    CHECK (
      completed_at IS NULL
      OR
      (
        ready_at IS NOT NULL
        AND completed_at >= ready_at
      )
    )
);

CREATE UNIQUE INDEX one_order_per_guest_session_uidx
  ON public.orders (guest_session_id)
  WHERE guest_session_id IS NOT NULL;

CREATE INDEX orders_branch_status_created_idx
  ON public.orders (
    branch_id,
    status,
    created_at DESC
  );

CREATE INDEX orders_customer_created_idx
  ON public.orders (
    customer_id,
    created_at DESC
  );

CREATE INDEX orders_service_created_idx
  ON public.orders (
    service_code,
    created_at DESC
  );

CREATE INDEX orders_completed_idx
  ON public.orders (completed_at)
  WHERE completed_at IS NOT NULL;

CREATE TRIGGER set_orders_updated_at
BEFORE UPDATE ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;