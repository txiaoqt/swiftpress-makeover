-- Enum extension commits before the closure contract uses the new audit reason.
ALTER TYPE public.claim_token_invalidation_reason ADD VALUE IF NOT EXISTS 'order_closed';
