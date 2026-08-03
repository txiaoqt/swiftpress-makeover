BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Claim-token generation storage.
--
-- Dependency-safe application-table position:
--   34. claim_tokens
--
-- This migration intentionally does not:
--   - create release_records or any later application table
--   - create or alter enum types
--   - generate, hash, encrypt, display, or verify tokens
--   - choose cryptographic algorithms or key-management methods
--   - implement PIN attempt rate limiting
--   - create claim, ready, regeneration, or release functions
--   - create validation or direct-mutation triggers
--   - enable Row Level Security
--   - create RLS policies, grants, revokes, or views
--   - insert seed data
--
-- Later protected workflows remain responsible for:
--   - generating secure QR/PIN token material
--   - hashing, encrypting, and fingerprinting token material
--   - allowing tokens only for Ready for Claiming orders
--   - invalidating the previous generation during regeneration
--   - clearing encrypted_token during invalidation
--   - invalidating the active token during order completion
--   - enforcing branch, ownership, payment, and actor rules
--   - denying direct application INSERT, UPDATE, and DELETE
-- ============================================================

CREATE TABLE public.claim_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  order_id uuid NOT NULL,

  generation_number smallint NOT NULL,

  status public.claim_token_status NOT NULL
    DEFAULT 'active',

  token_hash text NOT NULL,

  encrypted_token text,

  token_fingerprint text NOT NULL,

  generated_by uuid,

  created_at timestamptz NOT NULL DEFAULT now(),

  invalidated_at timestamptz,

  invalidation_reason
    public.claim_token_invalidation_reason,

  invalidated_by uuid,

  CONSTRAINT claim_tokens_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT claim_tokens_generated_by_fkey
    FOREIGN KEY (generated_by)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT claim_tokens_invalidated_by_fkey
    FOREIGN KEY (invalidated_by)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT claim_tokens_order_generation_key
    UNIQUE (order_id, generation_number),

  CONSTRAINT claim_tokens_generation_number_check
    CHECK (generation_number > 0),

  CONSTRAINT claim_tokens_state_check
    CHECK (
      (
        status = 'active'
        AND encrypted_token IS NOT NULL
        AND invalidated_at IS NULL
        AND invalidation_reason IS NULL
      )
      OR
      (
        status = 'invalidated'
        AND encrypted_token IS NULL
        AND invalidated_at IS NOT NULL
        AND invalidation_reason IS NOT NULL
      )
    )
);

CREATE UNIQUE INDEX one_active_claim_token_per_order_idx
  ON public.claim_tokens (order_id)
  WHERE status = 'active';

CREATE INDEX claim_tokens_order_generation_idx
  ON public.claim_tokens (
    order_id,
    generation_number DESC
  );

COMMIT;
