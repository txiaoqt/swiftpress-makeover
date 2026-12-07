-- Correct installation backfill under the existing trusted worker RLS context.
-- No cancellation, payment observation or Storage deletion occurs here.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='15s';
CREATE TEMP TABLE customer_exit_backfill_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regclass('swiftpress_customer_exit.sessions') IS NULL
  OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole
    AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Customer session backfill prerequisites differ' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $backfill$
DECLARE previous_claims text := current_setting('request.jwt.claims',true);
BEGIN
 -- Existing protected readers intentionally require trusted service claims.
 -- Limit that context to this installer block, then restore it explicitly.
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 INSERT INTO swiftpress_customer_exit.sessions(submission_id,disconnect_after)
 SELECT s.id,greatest(s.created_at+interval '24 hours',clock_timestamp()+interval '15 minutes',
  public.legacy_customer_order_active(s.id))
 FROM public.order_submissions s
 WHERE swiftpress_customer_exit.eligible(s.id)
 ON CONFLICT(submission_id) DO NOTHING;
 PERFORM set_config('request.jwt.claims',coalesce(previous_claims,''),true);
END $backfill$;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $postcondition$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM customer_exit_backfill_members)
  UNION ALL (SELECT * FROM customer_exit_backfill_members EXCEPT SELECT * FROM pg_auth_members)) THEN
  RAISE EXCEPTION 'Customer backfill changed installer memberships' USING ERRCODE='55000';
 END IF;
END $postcondition$;
COMMIT;
