BEGIN;

-- Repair the Package 2 cancellation RPC ACLs under their actual owners.
-- Function bodies, ownership, RLS, and cancellation behavior remain unchanged.

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION
  public.request_registered_customer_active_order_cancellation(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.request_registered_customer_active_order_cancellation(uuid)
TO authenticated;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

REVOKE ALL ON FUNCTION
  public.is_registered_customer_analysis_cancellation_requested(uuid),
  public.retire_registered_customer_canceled_analysis(uuid),
  public.finalize_registered_customer_active_order_cancellation(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.is_registered_customer_analysis_cancellation_requested(uuid),
  public.retire_registered_customer_canceled_analysis(uuid),
  public.finalize_registered_customer_active_order_cancellation(uuid)
TO service_role;

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;

COMMIT;
