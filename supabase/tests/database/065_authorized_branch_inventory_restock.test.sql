BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

-- Protected function structure and ACL contract.
SELECT has_function(
  'public',
  'restock_branch_inventory',
  ARRAY['uuid', 'numeric', 'text', 'text'],
  'protected branch inventory restock function exists'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(proowner)
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ),
  'swiftpress_function_owner',
  'restock uses the established protected-function owner'
);

SELECT ok(
  (
    SELECT prosecdef
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ),
  'restock is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT proconfig
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'restock has the exact safe search_path'
);

SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ) LIKE '%FOR UPDATE%',
  'restock locks the assigned branch inventory row'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.restock_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.restock_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.restock_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  ),
  'only authenticated callers can reach the role-protected restock RPC'
);

-- Isolated fixture data. User triggers are disabled only inside this rollback.
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-0000-0000-000000650001', 'Restock Branch A 065', 'Restock Address A 065', true),
  ('00000000-0000-0000-0000-000000650002', 'Restock Branch B 065', 'Restock Address B 065', true)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name, address = EXCLUDED.address, is_active = EXCLUDED.is_active;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000650101', 'authenticated', 'authenticated',
    'restock-customer-065@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000650102', 'authenticated', 'authenticated',
    'restock-admin-a-065@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000650103', 'authenticated', 'authenticated',
    'restock-admin-b-065@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000650101', 'Restock Customer 065', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000650102', 'Restock Admin A 065', 'branch_admin', '00000000-0000-0000-0000-000000650001', true),
  ('00000000-0000-0000-0000-000000650103', 'Restock Admin B 065', 'branch_admin', '00000000-0000-0000-0000-000000650002', true)
ON CONFLICT (id) DO UPDATE
SET full_name = EXCLUDED.full_name,
    role = EXCLUDED.role,
    branch_id = EXCLUDED.branch_id,
    is_active = EXCLUDED.is_active;

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;

INSERT INTO public.inventory_items (
  id, code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold, is_active, is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000650201',
  'restock_contract_item_065',
  'Restock Contract Item 065',
  'paper',
  'sheet',
  'ream',
  500,
  2,
  true,
  false
)
ON CONFLICT (id) DO UPDATE
SET is_active = true;

INSERT INTO public.branch_inventory (
  branch_id, inventory_item_id, quantity_on_hand, minimum_threshold
)
VALUES
  ('00000000-0000-0000-0000-000000650001', '00000000-0000-0000-0000-000000650201', 10.0000, 2.0000),
  ('00000000-0000-0000-0000-000000650002', '00000000-0000-0000-0000-000000650201', 20.0000, 2.0000)
ON CONFLICT (branch_id, inventory_item_id) DO UPDATE
SET quantity_on_hand = EXCLUDED.quantity_on_hand,
    minimum_threshold = EXCLUDED.minimum_threshold;

-- Anonymous cannot execute the RPC at all.
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', 1,
    '65000000-0000-4000-8000-000000000001', NULL
  )$$,
  '42501',
  NULL::text,
  'anonymous callers cannot execute restock'
);
RESET ROLE;

-- An ordinary authenticated customer reaches the RPC but fails role authorization.
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000650101","role":"authenticated"}',
  true
);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', 1,
    '65000000-0000-4000-8000-000000000002', NULL
  )$$,
  '42501',
  'SwiftPress inventory restock requires an assigned Branch Admin',
  'an authenticated customer cannot restock inventory'
);
RESET ROLE;

-- Assigned Branch Admin input validation and successful own-branch restock.
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000650102","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', 0,
    '65000000-0000-4000-8000-000000000003', NULL
  )$$,
  '22023',
  NULL::text,
  'zero is not a valid restock quantity'
);
SELECT throws_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', -1,
    '65000000-0000-4000-8000-000000000004', NULL
  )$$,
  '22023',
  NULL::text,
  'negative restock quantity is rejected'
);
SELECT lives_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', 5.2500,
    '65000000-0000-4000-8000-000000000005', 'Supplier delivery'
  )$$,
  'the assigned Branch Admin can restock own-branch inventory'
);
RESET ROLE;

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000650001'
      AND inventory_item_id = '00000000-0000-0000-0000-000000650201'
  ),
  15.2500::numeric,
  'own-branch balance increases by the exact restock quantity'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key = '65000000-0000-4000-8000-000000000005'
  ),
  1::bigint,
  'successful restock inserts exactly one inventory transaction'
);

SELECT results_eq(
  $$
    SELECT transaction_type::text, quantity_before, quantity_delta,
           quantity_after, performed_by, reason
    FROM public.inventory_transactions
    WHERE idempotency_key = '65000000-0000-4000-8000-000000000005'
  $$,
  $$
    VALUES (
      'manual_restock'::text,
      10.0000::numeric,
      5.2500::numeric,
      15.2500::numeric,
      '00000000-0000-0000-0000-000000650102'::uuid,
      'Supplier delivery'::text
    )
  $$,
  'ledger type, before, delta, after, actor, and reason reconcile exactly'
);

-- A different branch cannot reuse Branch A authority or idempotency identity.
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000650103","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.restock_branch_inventory(
    '00000000-0000-0000-0000-000000650201', 5.2500,
    '65000000-0000-4000-8000-000000000005', 'Supplier delivery'
  )$$,
  '23505',
  NULL::text,
  'a wrong-branch operator cannot replay another branch restock request'
);
RESET ROLE;

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000650002'
      AND inventory_item_id = '00000000-0000-0000-0000-000000650201'
  ),
  20.0000::numeric,
  'the other branch remains unchanged after the denied replay'
);

-- A legitimate same-actor retry returns the prior result without adding again.
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000650102","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT is(
  (
    public.restock_branch_inventory(
      '00000000-0000-0000-0000-000000650201',
      5.2500,
      '65000000-0000-4000-8000-000000000005',
      'Supplier delivery'
    )->>'already_applied'
  )::boolean,
  true,
  'duplicate idempotency key returns the prior successful restock'
);
RESET ROLE;

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000650001'
      AND inventory_item_id = '00000000-0000-0000-0000-000000650201'
  ),
  15.2500::numeric,
  'a legitimate retry does not double-restock the balance'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key = '65000000-0000-4000-8000-000000000005'
  ),
  1::bigint,
  'a legitimate retry does not insert a second ledger row'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.branch_inventory', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.inventory_transactions', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.branch_inventory', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.inventory_transactions', 'INSERT'),
  'direct browser writes to both inventory base tables remain denied'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  40::bigint,
  'restock preserves exactly 40 public application tables'
);

SELECT * FROM finish();
ROLLBACK;
