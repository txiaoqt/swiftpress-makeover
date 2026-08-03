BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Append-only order-release and token-regeneration audit ledger.
--
-- Dependency-safe application-table position:
--   35. release_records
--
-- This migration intentionally does not:
--   - create notifications or any later application table
--   - create or alter enum types
--   - create release, token, inventory, notification, file,
--     or guest-session workflow functions
--   - create append-only or direct-mutation triggers
--   - enable Row Level Security
--   - create RLS policies, grants, revokes, or views
--   - implement token verification, inventory deduction,
--     notification delivery, retention, or session cleanup
--   - store raw QR/PIN credentials, token hashes, or encrypted
--     token representations
--   - insert seed or fixture data
--
-- Later protected workflows remain responsible for:
--   - authorizing the acting administrator and branch
--   - verifying order ownership, status, payment, and token
--   - matching snapshots to the referenced order
--   - atomically updating order and token state
--   - writing status, release, inventory, and notification rows
--   - applying guest-session and file-retention behavior
--   - preventing direct INSERT, UPDATE, and DELETE
-- ============================================================

CREATE TABLE public.release_records (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  order_id uuid NOT NULL,

  branch_id uuid NOT NULL,

  action_type public.release_action_type NOT NULL,

  verification_method public.verification_method,

  performed_by uuid NOT NULL,

  order_reference_snapshot text NOT NULL,

  customer_display_name_snapshot text NOT NULL,

  order_type_snapshot public.order_type NOT NULL,

  token_fingerprint text NOT NULL,

  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,

  occurred_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT release_records_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT release_records_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT release_records_performed_by_fkey
    FOREIGN KEY (performed_by)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT release_records_action_verification_check
    CHECK (
      (
        action_type = 'order_released'
        AND verification_method IS NOT NULL
      )
      OR
      (
        action_type = 'token_regenerated'
        AND verification_method IS NULL
      )
    )
);

CREATE INDEX release_records_branch_occurred_idx
  ON public.release_records (
    branch_id,
    occurred_at DESC
  );

CREATE INDEX release_records_order_idx
  ON public.release_records (order_id);

COMMIT;
