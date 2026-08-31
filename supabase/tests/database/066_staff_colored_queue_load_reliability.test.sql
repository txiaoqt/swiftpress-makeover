BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(15);

SELECT has_function(
  'public',
  'get_branch_colored_print_queue',
  ARRAY[]::text[],
  'staff Colored queue RPC exists'
);

SELECT is(
  (
    SELECT pg_get_userbyid(proowner)
    FROM pg_proc
    WHERE oid = 'public.get_branch_colored_print_queue()'::regprocedure
  ),
  'swiftpress_registered_order_owner',
  'queue RPC keeps the dedicated owner'
);

SELECT ok(
  (
    SELECT prosecdef
    FROM pg_proc
    WHERE oid = 'public.get_branch_colored_print_queue()'::regprocedure
  ),
  'queue RPC remains SECURITY DEFINER'
);

SELECT is(
  (
    SELECT proconfig
    FROM pg_proc
    WHERE oid = 'public.get_branch_colored_print_queue()'::regprocedure
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'queue RPC has the exact safe search path'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_branch_colored_print_queue()',
    'EXECUTE'
  ),
  'authenticated callers can reach the protected RPC'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_branch_colored_print_queue()',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_branch_colored_print_queue()',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_proc AS p
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) AS acl
    WHERE p.oid = 'public.get_branch_colored_print_queue()'::regprocedure
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ),
  'PUBLIC, anon, and service_role cannot execute the queue RPC'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%current_branch_id()%current_user_role()%branch_admin%',
  'queue RPC derives the assigned branch and requires Branch Admin role'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%o.branch_id = v_branch%',
  'queue RPC is assigned-branch isolated'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%o.service_code = ''colored_print''%'
  AND pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%o.queue_lane = ''standard''%',
  'queue RPC keeps Colored Print and Standard-lane filters'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%confirmed%processing%ready_for_claiming%',
  'queue RPC keeps the approved operational statuses'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%CASE o.status%processing%q.position NULLS FIRST%',
  'Processing-first and persisted queue-position ordering remains exact'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) LIKE '%source_pages_per_copy%printable_pages_per_copy%blank_pages_skipped_per_copy%',
  'queue display reads immutable paid-order production counts'
);

SELECT ok(
  pg_get_functiondef(
    'public.get_branch_colored_print_queue()'::regprocedure
  ) NOT LIKE '%swiftpress_colored_submission_production_counts%',
  'queue load no longer rescans RLS-protected analysis rows'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.orders', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.orders', 'SELECT'),
  'queue correction introduces no direct order-table read'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  40::bigint,
  'queue correction preserves exactly 40 application tables'
);

SELECT * FROM finish();

ROLLBACK;
