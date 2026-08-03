BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-customer Web Push subscription storage.
--
-- Dependency-safe application-table position:
--   37. push_subscriptions
--
-- This migration intentionally does not:
--   - create branch_inventory or any later table
--   - create or alter enum types
--   - create notification or Web Push delivery workflows
--   - create subscription-management functions
--   - enable Row Level Security
--   - create RLS policies, grants, revokes, or views
--   - add frontend, API, or service-worker behavior
--   - store delivery attempts, retries, outcomes, or errors
--   - insert seed or fixture data
--
-- The basic updated_at trigger is included because the
-- approved implementation sequence requires structural tables,
-- constraints, indexes, and required basic timestamp triggers
-- to be implemented together.
--
-- Later approved phases remain responsible for:
--   - customer ownership and subscription-management policies
--   - endpoint refresh, reactivation, rotation, and deactivation
--   - last_used_at workflow semantics
--   - Web Push delivery and backend credential access
--   - administrative access decisions
-- ============================================================

CREATE TABLE public.push_subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  customer_id uuid NOT NULL,

  endpoint text NOT NULL,

  p256dh_key text NOT NULL,

  auth_key text NOT NULL,

  user_agent text,

  is_active boolean NOT NULL DEFAULT true,

  last_used_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),

  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT push_subscriptions_customer_fkey
    FOREIGN KEY (customer_id)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT push_subscriptions_endpoint_key
    UNIQUE (endpoint)
);

CREATE TRIGGER set_push_subscriptions_updated_at
BEFORE UPDATE ON public.push_subscriptions
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;
