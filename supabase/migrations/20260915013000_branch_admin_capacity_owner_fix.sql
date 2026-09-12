-- Align migration 12000's internal capacity call chain with the existing
-- isolated Standard calculation authority. No business logic changes.

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.refresh_standard_estimates_after_capacity_change()
  OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.refresh_standard_estimates_after_slot_release()
  OWNER TO swiftpress_registered_order_owner;

SET ROLE swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role, postgres;
REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_capacity_change()
  FROM PUBLIC, anon, authenticated, service_role, postgres;
REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_slot_release()
  FROM PUBLIC, anon, authenticated, service_role, postgres;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
