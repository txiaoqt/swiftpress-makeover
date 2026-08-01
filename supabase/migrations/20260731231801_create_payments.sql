BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Online and counter payment-attempt records.
--
-- Dependency-safe table order:
--   payments
--
-- This migration intentionally does not:
--   - create queue_entries or later operational tables
--   - create or alter enum types
--   - insert seed data
--   - verify payment-provider callbacks
--   - create registered-payment or walk-in-payment functions
--   - create orders, history, queues, estimates, or
--     notifications as payment side effects
--   - enforce cross-table method, branch, order, or amount rules
--   - enforce terminal-payment immutability
--   - enable Row Level Security
--   - create RLS policies
--   - create grants, revokes, or reporting views
--
-- Protected workflow enforcement remains mandatory for:
--   - trusted payment verification
--   - complete idempotent callback handling
--   - payment-method and submission-type consistency
--   - branch, order, and submission consistency
--   - successful amount = locked submission total
--   - atomic registered payment and order creation
--   - atomic walk-in Pending-to-Confirmed confirmation
--   - terminal payment immutability
--   - denial of direct payment-success writes
-- ============================================================

CREATE TABLE public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  submission_id uuid NOT NULL,

  order_id uuid,

  branch_id uuid NOT NULL,

  method public.payment_method NOT NULL,

  status public.payment_status
    NOT NULL DEFAULT 'pending'::public.payment_status,

  amount numeric(12,2) NOT NULL,

  provider text,
  provider_reference text,

  idempotency_key text NOT NULL,

  paid_at timestamptz,
  failed_at timestamptz,
  expires_at timestamptz,

  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT payments_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT payments_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT payments_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT payments_idempotency_key_key
    UNIQUE (idempotency_key),

  CONSTRAINT payments_amount_check
    CHECK (amount > 0),

  CONSTRAINT payments_successful_paid_at_check
    CHECK (
      status <> 'successful'::public.payment_status
      OR paid_at IS NOT NULL
    ),

  CONSTRAINT payments_failed_failed_at_check
    CHECK (
      status <> 'failed'::public.payment_status
      OR failed_at IS NOT NULL
    ),

  CONSTRAINT payments_expired_expires_at_check
    CHECK (
      status <> 'expired'::public.payment_status
      OR expires_at IS NOT NULL
    ),

  CONSTRAINT payments_pending_timestamp_check
    CHECK (
      status <> 'pending'::public.payment_status
      OR
      (
        paid_at IS NULL
        AND failed_at IS NULL
      )
    )
);

CREATE UNIQUE INDEX one_successful_payment_per_submission_idx
  ON public.payments (submission_id)
  WHERE status = 'successful'::public.payment_status;

CREATE UNIQUE INDEX one_successful_payment_per_order_idx
  ON public.payments (order_id)
  WHERE status = 'successful'::public.payment_status
    AND order_id IS NOT NULL;

CREATE UNIQUE INDEX payments_provider_reference_uidx
  ON public.payments (
    provider,
    provider_reference
  )
  WHERE provider_reference IS NOT NULL;

CREATE INDEX payments_branch_paid_idx
  ON public.payments (
    branch_id,
    paid_at DESC
  )
  WHERE status = 'successful'::public.payment_status;

CREATE TRIGGER set_payments_updated_at
BEFORE UPDATE ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;