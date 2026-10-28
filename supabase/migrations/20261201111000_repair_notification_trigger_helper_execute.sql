-- The Processing notification producer is SECURITY DEFINER as
-- swiftpress_notification_owner. Its nested suppression trigger is invoker
-- and now calls the protected Manual identity helper. Keep the helper private.
BEGIN;
DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.swiftpress_notify_customer_processing()'::regprocedure
      AND proowner = 'swiftpress_notification_owner'::regrole
      AND prosecdef
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.suppress_registered_notification_for_walk_in_completed()'::regprocedure
      AND NOT prosecdef
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.swiftpress_manual_order_identity(uuid)'::regprocedure
      AND proowner = 'swiftpress_function_owner'::regrole
      AND prosecdef
  ) THEN
    RAISE EXCEPTION 'SwiftPress notification/helper authority differs from reviewed contract'
      USING ERRCODE = '55000';
  END IF;
END;
$verify$;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_order_identity(uuid)
  TO swiftpress_notification_owner;
RESET ROLE;
COMMIT;
