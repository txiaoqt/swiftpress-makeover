-- Remove browser-facing execution from the internal Standard queue-pause trigger function.
-- Preserve the pre-existing supabase_admin-granted postgres membership unchanged.

GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;

SET ROLE swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_queue_pause_change()
  FROM PUBLIC, anon, authenticated, service_role;

RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres
  GRANTED BY postgres;
