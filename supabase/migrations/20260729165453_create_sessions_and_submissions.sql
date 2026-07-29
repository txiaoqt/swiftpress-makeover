BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Guest-session and pre-order submission foundation.
--
-- Dependency-safe table order:
--   guest_sessions
--   order_submissions
--
-- access_token_hash is reserved for a cryptographic token hash.
-- This structural migration does not generate or hash raw tokens.
-- A later protected create_guest_session workflow must hash the
-- raw token before insertion and must never store or log it.
--
-- This migration intentionally does not:
--   - create orders or order_files
--   - create submission-detail or file-analysis tables
--   - create or alter enum types
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create protected guest-session functions
--   - create ACC functions
--   - create lifecycle validation triggers
-- ============================================================

-- ------------------------------------------------------------
-- GUEST SESSIONS
-- ------------------------------------------------------------

CREATE TABLE public.guest_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  branch_id uuid NOT NULL,

  access_token_hash text NOT NULL,

  status public.guest_session_status
    NOT NULL DEFAULT 'open'::public.guest_session_status,

  submission_expires_at timestamptz
    NOT NULL DEFAULT (now() + interval '30 minutes'),

  anchored_at timestamptz,
  fallback_expires_at timestamptz,

  terminated_at timestamptz,
  termination_reason
    public.guest_session_termination_reason,

  sanitized_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT guest_sessions_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT guest_sessions_access_token_hash_not_blank_check
    CHECK (trim(access_token_hash) <> ''),

  CONSTRAINT guest_sessions_submission_expiry_check
    CHECK (
      submission_expires_at > created_at
    ),

  CONSTRAINT guest_sessions_anchoring_history_check
    CHECK (
      (
        anchored_at IS NULL
        AND fallback_expires_at IS NULL
      )
      OR
      (
        anchored_at IS NOT NULL
        AND fallback_expires_at IS NOT NULL
        AND anchored_at >= created_at
        AND fallback_expires_at > anchored_at
      )
    ),

  CONSTRAINT guest_sessions_termination_timestamp_check
    CHECK (
      terminated_at IS NULL
      OR terminated_at >= created_at
    ),

  CONSTRAINT guest_sessions_termination_after_anchor_check
    CHECK (
      terminated_at IS NULL
      OR anchored_at IS NULL
      OR terminated_at >= anchored_at
    ),

  CONSTRAINT guest_sessions_status_state_check
    CHECK (
      (
        status = 'open'::public.guest_session_status
        AND anchored_at IS NULL
        AND fallback_expires_at IS NULL
        AND terminated_at IS NULL
        AND termination_reason IS NULL
        AND sanitized_at IS NULL
      )
      OR
      (
        status = 'anchored'::public.guest_session_status
        AND anchored_at IS NOT NULL
        AND fallback_expires_at IS NOT NULL
        AND fallback_expires_at > anchored_at
        AND terminated_at IS NULL
        AND termination_reason IS NULL
        AND sanitized_at IS NULL
      )
      OR
      (
        status = 'terminated'::public.guest_session_status
        AND terminated_at IS NOT NULL
        AND termination_reason IS NOT NULL
      )
    ),

  CONSTRAINT guest_sessions_sanitized_state_check
    CHECK (
      sanitized_at IS NULL
      OR
      (
        status = 'terminated'::public.guest_session_status
        AND terminated_at IS NOT NULL
        AND sanitized_at >= terminated_at
      )
    )
);

-- ------------------------------------------------------------
-- ORDER SUBMISSIONS
-- ------------------------------------------------------------

CREATE TABLE public.order_submissions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  branch_id uuid NOT NULL,

  customer_id uuid,
  guest_session_id uuid,

  service_code text NOT NULL,

  order_type public.order_type NOT NULL,

  status public.submission_status
    NOT NULL DEFAULT 'draft'::public.submission_status,

  paper_size public.paper_size,

  photo_option_id uuid,
  photo_material public.photo_material,

  book_title_line_count smallint NOT NULL DEFAULT 0,
  book_name_count smallint NOT NULL DEFAULT 0,

  quantity integer NOT NULL DEFAULT 1,
  total_pages integer,

  subtotal_amount numeric(12,2) NOT NULL DEFAULT 0.00,
  finishing_amount numeric(12,2) NOT NULL DEFAULT 0.00,
  addon_amount numeric(12,2) NOT NULL DEFAULT 0.00,
  total_amount numeric(12,2) NOT NULL DEFAULT 0.00,

  calculation_snapshot jsonb
    NOT NULL DEFAULT '{}'::jsonb,

  uses_provisional_configuration boolean
    NOT NULL DEFAULT false,

  branch_locked_at timestamptz,
  configuration_locked_at timestamptz,

  expires_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT order_submissions_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_submissions_customer_fkey
    FOREIGN KEY (customer_id)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_submissions_guest_session_fkey
    FOREIGN KEY (guest_session_id)
    REFERENCES public.guest_sessions(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_submissions_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT order_submissions_photo_option_fkey
    FOREIGN KEY (photo_option_id)
    REFERENCES public.photo_print_options(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_submissions_ownership_check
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

  CONSTRAINT order_submissions_walk_in_service_check
    CHECK (
      order_type <> 'walk_in'::public.order_type
      OR service_code <> 'tarpaulin_printing'
    ),

  CONSTRAINT order_submissions_quantity_check
    CHECK (quantity > 0),

  CONSTRAINT order_submissions_book_title_count_check
    CHECK (book_title_line_count >= 0),

  CONSTRAINT order_submissions_book_name_count_check
    CHECK (book_name_count >= 0),

  CONSTRAINT order_submissions_total_pages_check
    CHECK (
      total_pages IS NULL
      OR total_pages > 0
    ),

  CONSTRAINT order_submissions_subtotal_check
    CHECK (subtotal_amount >= 0),

  CONSTRAINT order_submissions_finishing_amount_check
    CHECK (finishing_amount >= 0),

  CONSTRAINT order_submissions_addon_amount_check
    CHECK (addon_amount >= 0),

  CONSTRAINT order_submissions_total_amount_check
    CHECK (total_amount >= 0),

  CONSTRAINT order_submissions_total_calculation_check
    CHECK (
      total_amount =
        subtotal_amount +
        finishing_amount +
        addon_amount
    )
);

-- ------------------------------------------------------------
-- UNIQUE TOKEN-HASH INDEX
-- ------------------------------------------------------------

CREATE UNIQUE INDEX guest_sessions_token_hash_uidx
  ON public.guest_sessions (access_token_hash);

-- ------------------------------------------------------------
-- LOOKUP AND CLEANUP INDEXES
-- ------------------------------------------------------------

-- Initial Open-session expiration scanning.
CREATE INDEX guest_sessions_submission_expiry_idx
  ON public.guest_sessions (
    status,
    submission_expires_at
  );

-- Anchored-session fallback-expiration scanning.
CREATE INDEX guest_sessions_fallback_expiry_idx
  ON public.guest_sessions (
    status,
    fallback_expires_at
  );

-- Branch-scoped guest-session status lookup.
CREATE INDEX guest_sessions_branch_status_idx
  ON public.guest_sessions (
    branch_id,
    status
  );

-- Registered-customer submission-history lookup.
CREATE INDEX submissions_customer_status_idx
  ON public.order_submissions (
    customer_id,
    status,
    created_at DESC
  );

-- Guest-session submission lookup.
CREATE INDEX submissions_guest_session_idx
  ON public.order_submissions (
    guest_session_id
  );

-- Branch submission-workload and status lookup.
CREATE INDEX submissions_branch_status_idx
  ON public.order_submissions (
    branch_id,
    status,
    created_at DESC
  );

-- Service submission-history lookup.
CREATE INDEX submissions_service_idx
  ON public.order_submissions (
    service_code,
    created_at DESC
  );

-- ------------------------------------------------------------
-- UPDATED_AT TRIGGERS
-- ------------------------------------------------------------

CREATE TRIGGER set_guest_sessions_updated_at
BEFORE UPDATE ON public.guest_sessions
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_order_submissions_updated_at
BEFORE UPDATE ON public.order_submissions
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;