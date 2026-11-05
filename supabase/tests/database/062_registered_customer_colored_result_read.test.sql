BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;

SELECT plan(10);

SELECT is(
  (
    SELECT pg_get_userbyid(proowner)
    FROM pg_proc
    WHERE oid = 'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ),
  'swiftpress_function_owner',
  'Colored result read uses the established protected customer-result owner'
);

SELECT function_returns(
  'public',
  'get_registered_customer_colored_print_analysis_results',
  ARRAY['uuid'],
  'jsonb',
  'Colored result read keeps its JSON projection contract'
);

SELECT is(
  (
    SELECT prosecdef
    FROM pg_proc
    WHERE oid = 'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ),
  true,
  'Colored result read remains SECURITY DEFINER'
);

SELECT is(
  (
    SELECT proconfig
    FROM pg_proc
    WHERE oid = 'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'Colored result read keeps the hardened search_path'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.file_page_analyses',
    'analysis_payload',
    'SELECT'
  ),
  'Protected result owner receives only the missing persisted payload read'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_registered_customer_colored_print_analysis_results(uuid)',
    'EXECUTE'
  ),
  'Authenticated customers retain result-read execution'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_colored_print_analysis_results(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_registered_customer_colored_print_analysis_results(uuid)',
    'EXECUTE'
  ),
  'Anonymous and browser-visible service roles cannot execute the result read'
);

SELECT is(
  (
    SELECT provolatile
    FROM pg_proc
    WHERE oid = 'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ),
  's'::"char",
  'Colored result retrieval remains a stable persisted-data read'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ) NOT LIKE '%requeue_registered_customer%'
  AND pg_get_functiondef(
    'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ) NOT LIKE '%complete_registered_customer_file_analysis%'
  AND pg_get_functiondef(
    'public.get_registered_customer_colored_print_analysis_results(uuid)'::regprocedure
  ) NOT LIKE '%request_registered_customer_file_analysis%','Colored result retrieval cannot requeue, recompute, or complete analysis'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  43,
  'exactly 43 public application tables remain'
);

SELECT * FROM finish();

ROLLBACK;
