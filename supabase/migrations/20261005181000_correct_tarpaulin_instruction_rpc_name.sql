BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;

ALTER FUNCTION public.set_registered_customer_tarpaulin_configuration_with_instructio(
  uuid, uuid, uuid, boolean, integer, text, boolean, boolean, text
) RENAME TO set_registered_customer_tarpaulin_config_with_instructions;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

NOTIFY pgrst, 'reload schema';

COMMIT;
