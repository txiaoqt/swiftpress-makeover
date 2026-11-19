-- Human-approved Unified Ordering correction: initial Guest Photo read only.
-- Token/session and derived-branch checks remain in the unchanged facade/engine.
-- Existing branch-locked mutation and file policies remain unchanged.
BEGIN;
SET LOCAL lock_timeout = '2s';
SET LOCAL statement_timeout = '10s';
DO $guard$
BEGIN
  IF current_user <> 'postgres'
     OR NOT EXISTS (
       SELECT 1 FROM pg_catalog.pg_policy
       WHERE polrelid = 'public.order_submissions'::regclass
         AND polname = 'order_submissions_photo_actor_engine_all'
         AND polcmd = '*' AND polpermissive
         AND polroles = ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]
         AND md5(pg_catalog.pg_get_expr(polqual, polrelid)) = '58b96d0169312a8d57d47c1942da178d'
     )
     OR EXISTS (
       SELECT 1 FROM pg_catalog.pg_policy
       WHERE polrelid = 'public.order_submissions'::regclass
         AND polname = 'order_submissions_guest_photo_initial_configuration_select'
     ) THEN
    RAISE EXCEPTION 'Guest Photo predecessor differs; review required' USING ERRCODE = '55000';
  END IF;
END $guard$;

CREATE POLICY order_submissions_guest_photo_initial_configuration_select
ON public.order_submissions
FOR SELECT TO swiftpress_customer_configuration_owner
USING (
  service_code = 'photo_print'
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'draft'
  AND branch_locked_at IS NULL
  AND configuration_locked_at IS NULL
  AND expires_at > pg_catalog.clock_timestamp()
);
COMMIT;
