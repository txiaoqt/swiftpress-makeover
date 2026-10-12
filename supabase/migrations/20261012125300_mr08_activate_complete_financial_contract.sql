-- Expose arrangements only after every financial, closure, release and projection dependency exists.
BEGIN;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_mr08_contract_ready() RETURNS void LANGUAGE plpgsql STABLE SET search_path='pg_catalog' AS $f$
BEGIN RETURN; END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr08_contract_ready() FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
COMMIT;
