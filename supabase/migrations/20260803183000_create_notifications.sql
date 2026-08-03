BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Persistent in-app notifications for registered customers.
--
-- Dependency-safe application-table position:
--   36. notifications
--
-- This migration intentionally does not:
--   - create push_subscriptions or any later table
--   - create or alter enum types
--   - create notification-producing workflow functions
--   - create Web Push delivery behavior
--   - create guest Realtime behavior
--   - create read-state or mutation-protection triggers
--   - enable Row Level Security
--   - create RLS policies, grants, revokes, or views
--   - add frontend, service-worker, or API behavior
--   - insert seed or fixture data
--
-- Later protected workflow and security phases remain
-- responsible for:
--   - creating confirmed, ready, and completed notifications
--   - authorizing notification insertion
--   - allowing registered customers to read their own rows
--   - defining the approved read_at update mechanism
--   - preventing mutation of all fields except read_at
--   - resolving Branch Admin access, when applicable
--   - enforcing RLS and direct-access boundaries
-- ============================================================

CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  customer_id uuid NOT NULL,

  order_id uuid,

  type public.notification_type NOT NULL,

  title text NOT NULL,

  body text NOT NULL,

  data jsonb NOT NULL DEFAULT '{}'::jsonb,

  read_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT notifications_customer_fkey
    FOREIGN KEY (customer_id)
    REFERENCES public.profiles(id)
    ON DELETE RESTRICT,

  CONSTRAINT notifications_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT
);

CREATE INDEX notifications_customer_unread_idx
  ON public.notifications (
    customer_id,
    read_at,
    created_at DESC
  );

COMMIT;
