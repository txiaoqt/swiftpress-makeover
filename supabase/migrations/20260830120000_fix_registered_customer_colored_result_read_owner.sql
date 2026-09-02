BEGIN;

-- The Colored result projection is a customer-owned persisted-result read,
-- not a commercial order mutation.  Run it through the established protected
-- result-reader owner so its narrow setup RLS chain does not expand through
-- the commercial owner policies for every persisted page.
GRANT SELECT (analysis_payload)
ON TABLE public.file_page_analyses
TO swiftpress_function_owner;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_registered_order_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT swiftpress_function_owner
TO swiftpress_registered_order_owner
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

REVOKE ALL
ON FUNCTION public.get_registered_customer_colored_print_analysis_results(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.get_registered_customer_colored_print_analysis_results(uuid)
TO authenticated;

ALTER FUNCTION public.get_registered_customer_colored_print_analysis_results(uuid)
OWNER TO swiftpress_function_owner;

RESET ROLE;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner
FROM postgres;

COMMIT;
