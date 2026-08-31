BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(6);

SELECT is(
  (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.enforce_colored_printable_output()'::regprocedure),
  'swiftpress_registered_order_owner',
  'Colored printable-output guard retains its dedicated owner'
);
SELECT ok(
  (SELECT prosecdef AND 'search_path=pg_catalog'=ANY(COALESCE(proconfig,ARRAY[]::text[])) FROM pg_proc WHERE oid='public.enforce_colored_printable_output()'::regprocedure),
  'Colored printable-output guard remains SECURITY DEFINER with the hardened search path'
);
SELECT ok(
  NOT has_function_privilege('anon','public.enforce_colored_printable_output()','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.enforce_colored_printable_output()','EXECUTE')
  AND NOT has_function_privilege('service_role','public.enforce_colored_printable_output()','EXECUTE'),
  'Colored printable-output guard remains trigger-only'
);
SELECT is(
  (SELECT count(*) FROM pg_trigger WHERE tgfoid='public.enforce_colored_printable_output()'::regprocedure AND NOT tgisinternal),
  3::bigint,
  'Colored printable-output guard remains attached to submission, payment, and order transitions'
);
SELECT ok(
  pg_get_functiondef('public.enforce_colored_printable_output()'::regprocedure) LIKE '%ELSIF TG_TABLE_NAME=''orders'' THEN%IF NEW.total_pages IS DISTINCT FROM v_source THEN%',
  'only the orders trigger branch reads the order total-pages snapshot'
);
SELECT ok(
  pg_get_functiondef('public.enforce_colored_printable_output()'::regprocedure) NOT LIKE '%TG_TABLE_NAME=''orders'' AND NEW.total_pages%',
  'payment rows cannot evaluate the orders-only total_pages field'
);

SELECT * FROM finish();
ROLLBACK;
