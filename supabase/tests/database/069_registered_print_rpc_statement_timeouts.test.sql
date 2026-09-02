BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;

SELECT plan(6);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc
    WHERE oid IN (
      'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
      'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,
      'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,
      'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
      'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure
    )
      AND COALESCE(proconfig,'{}'::text[]) @> ARRAY['statement_timeout=60s']::text[]
  ),
  6::bigint,
  'all bounded Registered Print RPCs have statement_timeout=60s'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc
    WHERE oid IN (
      'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
      'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,
      'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,
      'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
      'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure
    )
      AND COALESCE(proconfig,'{}'::text[]) @> ARRAY['search_path=pg_catalog']::text[]
  ),
  6::bigint,
  'all bounded Registered Print RPCs retain the safe search_path'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc
    WHERE oid IN (
      'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
      'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,
      'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,
      'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
      'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure
    )
      AND pg_catalog.pg_get_userbyid(proowner)='swiftpress_registered_order_owner'
  ),
  6::bigint,
  'all bounded Registered Print RPCs retain the isolated owner'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc
    WHERE oid IN (
      'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
      'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,
      'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,
      'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
      'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure
    )
      AND prosecdef
  ),
  6::bigint,
  'all bounded Registered Print RPCs remain SECURITY DEFINER'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(function_record.proacl,pg_catalog.acldefault('f',function_record.proowner))
    ) AS privilege_record
    WHERE function_record.oid IN (
      'public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,
      'public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,
      'public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,
      'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,
      'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
      'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure
    )
      AND privilege_record.grantee=0
      AND privilege_record.privilege_type='EXECUTE'
  )
  AND NOT has_function_privilege('anon','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.calculate_registered_customer_colored_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.proceed_registered_customer_bw_print_submission(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.proceed_registered_customer_colored_print_submission(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.get_or_create_registered_customer_paymongo_payment(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE')
  AND has_function_privilege('authenticated','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND has_function_privilege('authenticated','public.calculate_registered_customer_colored_print_cost(uuid)','EXECUTE')
  AND has_function_privilege('authenticated','public.proceed_registered_customer_bw_print_submission(uuid)','EXECUTE')
  AND has_function_privilege('authenticated','public.proceed_registered_customer_colored_print_submission(uuid)','EXECUTE')
  AND has_function_privilege('authenticated','public.get_or_create_registered_customer_paymongo_payment(uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.calculate_registered_customer_bw_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.calculate_registered_customer_colored_print_cost(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.proceed_registered_customer_bw_print_submission(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.proceed_registered_customer_colored_print_submission(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.get_or_create_registered_customer_paymongo_payment(uuid)','EXECUTE')
  AND has_function_privilege('service_role','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE'),
  'bounded Registered Print RPC EXECUTE exposure remains unchanged'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members
    WHERE roleid =
      'swiftpress_registered_order_owner'::regrole
      AND member = 'postgres'::regrole
      AND (
        inherit_option
        OR set_option
      )
  ),
  'timeout migration leaves no inherited or settable postgres access to the isolated Registered-order owner'
);

SELECT * FROM finish();

ROLLBACK;
