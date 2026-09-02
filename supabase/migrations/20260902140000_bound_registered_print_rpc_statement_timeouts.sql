BEGIN;

SET ROLE postgres;

GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

ALTER FUNCTION public.calculate_registered_customer_bw_print_cost(uuid)
  SET statement_timeout TO '60s';

ALTER FUNCTION public.calculate_registered_customer_colored_print_cost(uuid)
  SET statement_timeout TO '60s';

ALTER FUNCTION public.proceed_registered_customer_bw_print_submission(uuid)
  SET statement_timeout TO '60s';

ALTER FUNCTION public.proceed_registered_customer_colored_print_submission(uuid)
  SET statement_timeout TO '60s';

ALTER FUNCTION public.get_or_create_registered_customer_paymongo_payment(uuid)
  SET statement_timeout TO '60s';

ALTER FUNCTION public.confirm_registered_customer_paymongo_payment(
  uuid,
  text,
  text,
  bigint,
  timestamp with time zone,
  text,
  boolean
)
  SET statement_timeout TO '60s';

SET ROLE postgres;

REVOKE swiftpress_registered_order_owner FROM postgres;

RESET ROLE;

COMMIT;
