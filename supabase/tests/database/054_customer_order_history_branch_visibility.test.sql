BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(proowner)
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_orders()'::regprocedure),
  'swiftpress_registered_order_owner',
  'customer order history retains the isolated Registered-order owner'
);

SELECT ok(
  (SELECT prosecdef
     AND provolatile = 's'
     AND 'search_path=pg_catalog' = ANY(COALESCE(proconfig, ARRAY[]::text[]))
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_orders()'::regprocedure),
  'customer order history remains stable SECURITY DEFINER with a safe search path'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_registered_customer_orders()',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_orders()',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_registered_customer_orders()',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS privilege_record
    WHERE function_record.oid =
      'public.get_registered_customer_orders()'::regprocedure
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'customer order history retains its least-privilege execute ACL'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.orders', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.branches', 'SELECT'),
  'branch display adds no authenticated base-table SELECT privilege'
);

SELECT ok(
  pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.get_registered_customer_orders()'::regprocedure
    ),
    'current_branch_id'
  ) = 0,
  'customer order history does not depend on the caller current branch'
);

SELECT matches(
  pg_catalog.pg_get_functiondef(
    'public.get_registered_customer_orders()'::regprocedure
  ),
  'order_record.customer_id = public.current_profile_id\(\)',
  'customer order history remains explicitly scoped to authenticated ownership'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  (
    '00000000-0000-0000-0000-000000540001',
    'History Alpha 054',
    'History Address Alpha 054',
    true
  ),
  (
    '00000000-0000-0000-0000-000000540002',
    'History Beta 054',
    'History Address Beta 054',
    true
  );

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000540011',
    'authenticated', 'authenticated',
    'history-owner-054@example.invalid', '', now(), '{}', '{}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000540012',
    'authenticated', 'authenticated',
    'history-other-054@example.invalid', '', now(), '{}', '{}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000540013',
    'authenticated', 'authenticated',
    'history-alpha-admin-054@example.invalid', '', now(), '{}', '{}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000540014',
    'authenticated', 'authenticated',
    'history-beta-admin-054@example.invalid', '', now(), '{}', '{}', now(), now()
  );

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  (
    '00000000-0000-0000-0000-000000540011',
    'History Owner 054', 'customer', NULL, true
  ),
  (
    '00000000-0000-0000-0000-000000540012',
    'History Other 054', 'customer', NULL, true
  ),
  (
    '00000000-0000-0000-0000-000000540013',
    'History Alpha Admin 054', 'branch_admin',
    '00000000-0000-0000-0000-000000540001', true
  ),
  (
    '00000000-0000-0000-0000-000000540014',
    'History Beta Admin 054', 'branch_admin',
    '00000000-0000-0000-0000-000000540002', true
  );

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, total_pages, subtotal_amount, finishing_amount,
  addon_amount, total_amount, branch_locked_at, configuration_locked_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000540101',
    '00000000-0000-0000-0000-000000540001',
    '00000000-0000-0000-0000-000000540011',
    'book_binding', 'registered', 'converted', 'a4', 1, 12,
    100, 0, 0, 100, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000540102',
    '00000000-0000-0000-0000-000000540002',
    '00000000-0000-0000-0000-000000540011',
    'bw_print', 'registered', 'converted', 'a4', 1, 8,
    80, 0, 0, 80, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000540103',
    '00000000-0000-0000-0000-000000540001',
    '00000000-0000-0000-0000-000000540011',
    'book_binding', 'registered', 'draft', 'a4', 1, NULL,
    0, 0, 0, 0, NULL, NULL
  ),
  (
    '00000000-0000-0000-0000-000000540104',
    '00000000-0000-0000-0000-000000540001',
    '00000000-0000-0000-0000-000000540012',
    'book_binding', 'registered', 'converted', 'a4', 1, 6,
    60, 0, 0, 60, now(), now()
  );

INSERT INTO public.orders (
  id, order_reference, submission_id, branch_id, customer_id,
  service_code, order_type, status, queue_lane, quantity, paper_size,
  total_pages, total_amount, customer_display_name_snapshot,
  service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000540201',
    'SP-054-ALPHA',
    '00000000-0000-0000-0000-000000540101',
    '00000000-0000-0000-0000-000000540001',
    '00000000-0000-0000-0000-000000540011',
    'book_binding', 'registered', 'confirmed', 'standard', 1, 'a4',
    12, 100, 'History Owner 054', 'Book Binding', '{}',
    now() - interval '2 hours', now() - interval '2 hours'
  ),
  (
    '00000000-0000-0000-0000-000000540202',
    'SP-054-BETA',
    '00000000-0000-0000-0000-000000540102',
    '00000000-0000-0000-0000-000000540002',
    '00000000-0000-0000-0000-000000540011',
    'bw_print', 'registered', 'confirmed', 'standard', 1, 'a4',
    8, 80, 'History Owner 054', 'B&W Print', '{}',
    now() - interval '1 hour', now() - interval '1 hour'
  ),
  (
    '00000000-0000-0000-0000-000000540204',
    'SP-054-OTHER',
    '00000000-0000-0000-0000-000000540104',
    '00000000-0000-0000-0000-000000540001',
    '00000000-0000-0000-0000-000000540012',
    'book_binding', 'registered', 'confirmed', 'standard', 1, 'a4',
    6, 60, 'History Other 054', 'Book Binding', '{}',
    now() - interval '30 minutes', now() - interval '30 minutes'
  );

INSERT INTO public.queue_entries (
  order_id, branch_id, queue_lane, position, enqueued_at
)
VALUES (
  '00000000-0000-0000-0000-000000540201',
  '00000000-0000-0000-0000-000000540001',
  'standard', 1, now() - interval '2 hours'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000540011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(public.get_registered_customer_orders()),
  2,
  'the customer sees both owned historical orders across branches and services'
);

SELECT is(
  (
    SELECT order_payload ->> 'branch_name'
    FROM pg_catalog.jsonb_array_elements(
      public.get_registered_customer_orders()
    ) AS order_rows(order_payload)
    WHERE order_payload ->> 'order_reference' = 'SP-054-ALPHA'
  ),
  'History Alpha 054',
  'the older order resolves the branch stored by its order branch_id'
);

SELECT is(
  (
    SELECT order_payload ->> 'branch_name'
    FROM pg_catalog.jsonb_array_elements(
      public.get_registered_customer_orders()
    ) AS order_rows(order_payload)
    WHERE order_payload ->> 'order_reference' = 'SP-054-BETA'
  ),
  'History Beta 054',
  'service-independent history resolves a second persisted order branch'
);

SELECT is(
  public.get_registered_customer_order_detail(
    '00000000-0000-0000-0000-000000540201'
  ) ->> 'branch_name',
  'History Alpha 054',
  'order detail uses the same persisted historical order branch'
);

SELECT lives_ok(
  $$SELECT public.change_registered_customer_submission_branch(
    '00000000-0000-0000-0000-000000540103',
    '00000000-0000-0000-0000-000000540002'
  )$$,
  'a new unlocked customer submission can move to the newly selected branch'
);

RESET ROLE;

SELECT is(
  (SELECT branch_id
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000540103'),
  '00000000-0000-0000-0000-000000540002'::uuid,
  'new eligible submission state uses the newly selected branch'
);

SELECT is(
  (SELECT branch_id
   FROM public.orders
   WHERE id = '00000000-0000-0000-0000-000000540201'),
  '00000000-0000-0000-0000-000000540001'::uuid,
  'changing branch for new work does not mutate the old order branch_id'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000540011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(public.get_registered_customer_orders()),
  2,
  'the old cross-branch order remains visible after branch selection changes'
);

RESET ROLE;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000540012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(public.get_registered_customer_orders()),
  1,
  'another customer receives only their own order history'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_order_detail(
    '00000000-0000-0000-0000-000000540201'
  )$$,
  'P0002',
  'SwiftPress order is unavailable',
  'another customer cannot retrieve historical branch metadata by order ID'
);

RESET ROLE;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000540013","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(public.get_branch_book_binding_queue()),
  2,
  'staff assigned to the order branch retain access to that branch operational orders'
);

RESET ROLE;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000540014","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(public.get_branch_book_binding_queue()),
  0,
  'staff from another branch cannot see the historical order operationally'
);

RESET ROLE;

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  40::bigint,
  'branch visibility creates no 41st application table'
);

SELECT * FROM finish();
ROLLBACK;
