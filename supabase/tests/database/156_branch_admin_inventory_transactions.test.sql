BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

-- New protected function structure, ownership, volatility, and ACLs.
SELECT has_function(
  'public',
  'adjust_branch_inventory',
  ARRAY['uuid', 'numeric', 'text', 'text'],
  'manual adjustment function exists'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(proowner)
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.adjust_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ),
  'swiftpress_function_owner',
  'manual adjustment uses the protected-function owner'
);

SELECT ok(
  (
    SELECT prosecdef
      AND provolatile = 'v'
      AND proconfig = ARRAY['search_path=pg_catalog']::text[]
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.adjust_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ),
  'manual adjustment is volatile SECURITY DEFINER with the exact safe search_path'
);

SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.adjust_branch_inventory(uuid,numeric,text,text)'::regprocedure
  ) LIKE '%Direct inventory adjustment requires an active Super Admin%',
  'legacy adjustment is explicitly denied under MR-03'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.adjust_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.adjust_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.adjust_branch_inventory(uuid,numeric,text,text)',
    'EXECUTE'
  ),
  'only authenticated callers can reach the role-protected adjustment RPC'
);

SELECT has_function(
  'public',
  'get_branch_inventory_transactions',
  ARRAY['integer'],
  'branch inventory transaction reader exists'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(proowner)
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.get_branch_inventory_transactions(integer)'::regprocedure
  ),
  'swiftpress_function_owner',
  'transaction reader uses the protected-function owner'
);

SELECT ok(
  (
    SELECT prosecdef
      AND provolatile = 's'
      AND proconfig = ARRAY['search_path=pg_catalog']::text[]
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.get_branch_inventory_transactions(integer)'::regprocedure
  ),
  'transaction reader is stable SECURITY DEFINER with the exact safe search_path'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_function_identity_arguments(oid)
    FROM pg_catalog.pg_proc
    WHERE oid = 'public.get_branch_inventory_transactions(integer)'::regprocedure
  ),
  'p_page integer',
  'transaction reader accepts a page number and no caller branch identifier'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_branch_inventory_transactions(integer)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.get_branch_inventory_transactions(integer)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_branch_inventory_transactions(integer)',
    'EXECUTE'
  ),
  'only authenticated callers can reach the role-protected reader RPC'
);

SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.get_branch_inventory_transactions(integer)'::regprocedure
  ) LIKE '%ORDER BY transaction_record.created_at DESC, transaction_record.id DESC%'
  AND pg_catalog.pg_get_functiondef(
    'public.get_branch_inventory_transactions(integer)'::regprocedure
  ) LIKE '%LIMIT 25%',
  'reader definition fixes deterministic newest-first ordering and 25-row pages'
);

-- Isolated fixture data. User triggers are disabled only inside this rollback.
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-0000-0000-000000156001', 'Inventory Branch A 156', 'Inventory Address A 156', true),
  ('00000000-0000-0000-0000-000000156002', 'Inventory Branch B 156', 'Inventory Address B 156', true)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name, address = EXCLUDED.address, is_active = EXCLUDED.is_active;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000156101', 'authenticated', 'authenticated',
    'inventory-customer-156@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000156102', 'authenticated', 'authenticated',
    'inventory-admin-a-156@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000156103', 'authenticated', 'authenticated',
    'inventory-admin-b-156@example.invalid', '', now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000156101', 'Inventory Customer 156', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000156102', 'Inventory Admin A 156', 'branch_admin', '00000000-0000-0000-0000-000000156001', true),
  ('00000000-0000-0000-0000-000000156103', 'Inventory Admin B 156', 'branch_admin', '00000000-0000-0000-0000-000000156002', true)
ON CONFLICT (id) DO UPDATE
SET full_name = EXCLUDED.full_name,
    role = EXCLUDED.role,
    branch_id = EXCLUDED.branch_id,
    is_active = EXCLUDED.is_active;

-- Reuse an existing active Super Admin; synthesize one only when none exists.
CREATE TEMP TABLE mr03_sa156(id uuid PRIMARY KEY) ON COMMIT DROP;
DO $sa_fixture$
DECLARE actor uuid;
BEGIN
 SELECT id INTO actor FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
 IF actor IS NULL THEN
  actor:='00000000-0000-0000-0000-000000156199';
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
   VALUES(actor,'authenticated','authenticated','mr03-sa-156@example.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(actor,'MR03 Super Admin 156','super_admin',NULL,true);
 END IF;
 INSERT INTO mr03_sa156 VALUES(actor);
END $sa_fixture$;

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;

INSERT INTO public.inventory_items (
  id, code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold, is_active, is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000156201',
    'adjustment_contract_item_156',
    'Adjustment Contract Item 156',
    'paper',
    'sheet',
    'ream',
    500,
    2,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000156202',
    'inactive_adjustment_item_156',
    'Inactive Adjustment Item 156',
    'paper',
    'sheet',
    NULL,
    1,
    2,
    false,
    false
  ),
  (
    '00000000-0000-0000-0000-000000156203',
    'overflow_adjustment_item_156',
    'Overflow Adjustment Item 156',
    'paper',
    'sheet',
    NULL,
    1,
    2,
    true,
    false
  )
ON CONFLICT (id) DO UPDATE
SET is_active = EXCLUDED.is_active;

INSERT INTO public.branch_inventory (
  branch_id, inventory_item_id, quantity_on_hand, minimum_threshold
)
VALUES
  ('00000000-0000-0000-0000-000000156001', '00000000-0000-0000-0000-000000156201', 10.0000, 2.0000),
  ('00000000-0000-0000-0000-000000156002', '00000000-0000-0000-0000-000000156201', 50.0000, 2.0000),
  ('00000000-0000-0000-0000-000000156001', '00000000-0000-0000-0000-000000156202', 10.0000, 2.0000),
  ('00000000-0000-0000-0000-000000156001', '00000000-0000-0000-0000-000000156203', 9999999999.9999, 2.0000)
ON CONFLICT (branch_id, inventory_item_id) DO UPDATE
SET quantity_on_hand = EXCLUDED.quantity_on_hand,
    minimum_threshold = EXCLUDED.minimum_threshold;

-- Anonymous callers have no direct function ACL.
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.adjust_branch_inventory(
    '00000000-0000-0000-0000-000000156201', 1,
    '15600000-0000-4000-8000-000000000001', 'Anonymous correction'
  )$$,
  '42501',
  NULL::text,
  'anonymous callers cannot execute manual adjustment'
);
RESET ROLE;

-- An ordinary customer reaches both RPCs but fails their internal role checks.
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000156101","role":"authenticated"}',
  true
);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.adjust_branch_inventory(
    '00000000-0000-0000-0000-000000156201', 1,
    '15600000-0000-4000-8000-000000000002', 'Customer correction'
  )$$,
  '42501',
  'Direct inventory adjustment requires an active Super Admin',
  'an ordinary customer cannot adjust inventory'
);
SELECT throws_ok(
  $$SELECT public.get_branch_inventory_transactions(1)$$,
  '42501',
  'SwiftPress inventory transactions requires an assigned Branch Admin',
  'an ordinary customer cannot read inventory transactions'
);
RESET ROLE;

-- MR-03 removes direct Branch Admin stock mutation while preserving history reads.
SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000156102","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.adjust_branch_inventory('00000000-0000-0000-0000-000000156201',5,'15600000-0000-4000-8000-000000000011','Counted stock')$$,'42501','Direct inventory adjustment requires an active Super Admin','assigned Branch Admin cannot adjust through legacy RPC');
SELECT throws_ok($$SELECT public.restock_branch_inventory('00000000-0000-0000-0000-000000156201',1,'15600000-0000-4000-8000-000000000015','Delivery')$$,'42501','Direct inventory restocking requires an active Super Admin','assigned Branch Admin cannot restock through legacy RPC');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-0000-0000-000000156001' AND inventory_item_id='00000000-0000-0000-0000-000000156201'),10::numeric,'denied Branch Admin calls preserve balance');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key IN ('15600000-0000-4000-8000-000000000011','15600000-0000-4000-8000-000000000015')),0::bigint,'denied Branch Admin calls create no ledger rows');

-- Establish explicit zero-start provenance without fabricating successful Human operations.
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-0000-0000-000000156001','00000000-0000-0000-0000-000000156201','system_adjustment',10,0,10,NULL,'156-history-baseline','Isolated physical opening','{"source":"mr03_test_history"}');
-- Authorized Super Admin validation and successful signed adjustments (MR-03).
SELECT pg_catalog.set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',id,'role','authenticated')::text FROM mr03_sa156),true);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 0,
    '15600000-0000-4000-8000-000000000003', 'Zero correction'
  )$$,
  '22023',
  NULL::text,
  'zero adjustment is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 0.00001,
    '15600000-0000-4000-8000-000000000004', 'Excess precision'
  )$$,
  '22023',
  NULL::text,
  'adjustment precision beyond four decimal places is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 'NaN'::numeric,
    '15600000-0000-4000-8000-000000000005', 'Not finite'
  )$$,
  '22023',
  NULL::text,
  'NaN adjustment is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 'Infinity'::numeric,
    '15600000-0000-4000-8000-000000000006', 'Not finite'
  )$$,
  '22023',
  NULL::text,
  'infinite adjustment is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 1,
    '15600000-0000-4000-8000-000000000007', NULL
  )$$,
  '22023',
  NULL::text,
  'a missing adjustment reason is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 1,
    '15600000-0000-4000-8000-000000000008', '   '
  )$$,
  '22023',
  NULL::text,
  'a blank adjustment reason is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 1,
    '15600000-0000-4000-8000-000000000009', repeat('x', 201)
  )$$,
  '22023',
  NULL::text,
  'an adjustment reason over 200 characters is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156202', 1,
    '15600000-0000-4000-8000-000000000010', 'Inactive item'
  )$$,
  'P0002',
  NULL::text,
  'an inactive inventory item cannot be adjusted'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 1,
    'not-a-uuid', 'Invalid request identifier'
  )$$,
  '22023',
  NULL::text,
  'adjustment requires a UUID-shaped idempotency key'
);

SELECT lives_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 5.0000,
    '15600000-0000-4000-8000-000000000011', 'Counted unopened stock'
  )$$,
  'Super Admin positive adjustment is accepted for the explicit branch'
);

SELECT lives_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', -2.0000,
    '15600000-0000-4000-8000-000000000012', 'Corrected damaged stock'
  )$$,
  'negative adjustment is accepted when stock remains nonnegative'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', -20,
    '15600000-0000-4000-8000-000000000013', 'Would underflow'
  )$$,
  '22003',
  NULL::text,
  'an adjustment that would create negative stock is rejected'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156203', 1.0000,
    '15600000-0000-4000-8000-000000000014', 'Would overflow'
  )$$,
  '22003',
  NULL::text,
  'an adjustment that would overflow numeric(14,4) is rejected'
);

SELECT is(
  (
    public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
      '00000000-0000-0000-0000-000000156201',
      -2.0000,
      '15600000-0000-4000-8000-000000000012',
      'Corrected damaged stock'
    )->>'already_applied'
  )::boolean,
  true,
  'a legitimate exact retry returns the prior adjustment'
);

SELECT throws_ok(
  $$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', -1,
    '15600000-0000-4000-8000-000000000012', 'Changed operation'
  )$$,
  '23505',
  NULL::text,
  'changed reuse of an adjustment idempotency key is rejected'
);

SELECT lives_ok(
  $$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000156001',
    '00000000-0000-0000-0000-000000156201', 'ream', 1,
    '15600000-0000-4000-8000-000000000015', 'Compatible BA-6 restock'
  )$$,
  'Super Admin selected Reporting/Package restock remains compatible'
);
RESET ROLE;

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000156001'
      AND inventory_item_id = '00000000-0000-0000-0000-000000156201'
  ),
  513.0000::numeric,
  'successful adjustments and restock update the balance exactly once'
);

SELECT is(
  (
    SELECT quantity_on_hand
    FROM public.branch_inventory
    WHERE branch_id = '00000000-0000-0000-0000-000000156002'
      AND inventory_item_id = '00000000-0000-0000-0000-000000156201'
  ),
  50.0000::numeric,
  'the other branch balance is unchanged by the explicit-branch mutations'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key IN (
      '15600000-0000-4000-8000-000000000011',
      '15600000-0000-4000-8000-000000000012'
    )
      AND transaction_type = 'manual_adjustment'
  ),
  2::bigint,
  'each successful adjustment inserts exactly one manual-adjustment row'
);

SELECT results_eq(
  $$
    SELECT quantity_before, quantity_delta, quantity_after, performed_by, reason
    FROM public.inventory_transactions
    WHERE idempotency_key = '15600000-0000-4000-8000-000000000012'
  $$,
  $$
    VALUES (
      15.0000::numeric,
      -2.0000::numeric,
      13.0000::numeric,
      (SELECT id FROM mr03_sa156),
      'Corrected damaged stock'::text
    )
  $$,
  'manual adjustment preserves actor, reason, before, signed delta, and reconciled after'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key = '15600000-0000-4000-8000-000000000012'
  ),
  1::bigint,
  'an exact retry does not insert or apply the adjustment twice'
);

-- Add enough same-timestamp rows to prove deterministic paging and isolation.
INSERT INTO public.inventory_transactions (
  branch_id, inventory_item_id, transaction_type, quantity_delta,
  quantity_before, quantity_after, performed_by, idempotency_key,
  reason, metadata, created_at
)
SELECT
  '00000000-0000-0000-0000-000000156001'::uuid,
  '00000000-0000-0000-0000-000000156201'::uuid,
  'manual_restock'::public.inventory_transaction_type,
  1.0000,
  1.0000,
  2.0000,
  '00000000-0000-0000-0000-000000156102'::uuid,
  '15610000-0000-4000-8000-' || pg_catalog.lpad(series_value::text, 12, '0'),
  'Pagination fixture',
  pg_catalog.jsonb_build_object('secret_fixture_metadata', series_value),
  '2099-01-01 00:00:00+00'::timestamptz
FROM pg_catalog.generate_series(1, 26) AS series_value;

INSERT INTO public.inventory_transactions (
  branch_id, inventory_item_id, transaction_type, quantity_delta,
  quantity_before, quantity_after, performed_by, idempotency_key,
  reason, metadata, created_at
)
VALUES (
  '00000000-0000-0000-0000-000000156002',
  '00000000-0000-0000-0000-000000156201',
  'manual_restock',
  1.0000,
  50.0000,
  51.0000,
  '00000000-0000-0000-0000-000000156103',
  '15620000-0000-4000-8000-000000000001',
  'Wrong branch fixture',
  '{"must_not_leak":true}'::jsonb,
  '2100-01-01 00:00:00+00'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000156102","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_branch_inventory_transactions(1)->'items'
  ),
  25,
  'transaction reader returns exactly 25 rows on a full page'
);

SELECT is(
  (public.get_branch_inventory_transactions(1)->>'total_count')::integer,
  30,
  'transaction reader counts only the assigned branch rows'
);

SELECT is(
  (public.get_branch_inventory_transactions(2)->>'current_page')::integer,
  2,
  'transaction reader returns the requested second page'
);

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_branch_inventory_transactions(2)->'items'
  ),
  5,
  'transaction reader returns the remaining assigned-branch rows on page two'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(
      public.get_branch_inventory_transactions(1)->'items'
    ) AS item
    WHERE item->>'reason' = 'Wrong branch fixture'
  ),
  'wrong-branch transaction rows are excluded'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM (
      SELECT
        (item->>'id')::bigint AS id,
        pg_catalog.lag((item->>'id')::bigint) OVER (ORDER BY ordinal) AS previous_id
      FROM pg_catalog.jsonb_array_elements(
        public.get_branch_inventory_transactions(1)->'items'
      ) WITH ORDINALITY AS page_item(item, ordinal)
    ) AS ordered_items
    WHERE previous_id IS NOT NULL
      AND id >= previous_id
  ),
  'same-timestamp transaction rows use id descending as the deterministic tie-breaker'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(
      public.get_branch_inventory_transactions(2)->'items'
    ) AS item
    WHERE item->>'transaction_type' = 'manual_adjustment'
      AND (item->>'quantity_delta')::numeric = -2
      AND item->>'reason' = 'Corrected damaged stock'
  ),
  'authorized signed adjustment and reason appear correctly in the safe branch reader; actual writer is verified in the ledger'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(
      public.get_branch_inventory_transactions(2)->'items'
    ) AS item
    WHERE item->>'transaction_type' = 'manual_restock'
      AND item->>'reason' = 'Compatible BA-6 restock'
  ),
  'existing manual-restock ledger rows remain compatible with the reader'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(
      public.get_branch_inventory_transactions(1)->'items'
    ) AS item
    CROSS JOIN LATERAL pg_catalog.jsonb_object_keys(item) AS projected_key
    WHERE projected_key NOT IN (
      'id', 'inventory_item_id', 'item_display_name', 'item_code', 'base_unit',
      'transaction_type', 'quantity_delta', 'quantity_before', 'quantity_after',
      'actor_source', 'order_id', 'release_record_id', 'reason', 'created_at'
    )
  ),
  'transaction reader returns only the approved static projection'
);

SELECT ok(
  (public.get_branch_inventory_transactions(1)::text NOT LIKE '%metadata%')
  AND (public.get_branch_inventory_transactions(1)::text NOT LIKE '%idempotency_key%')
  AND (public.get_branch_inventory_transactions(1)::text NOT LIKE '%performed_by%')
  AND (public.get_branch_inventory_transactions(1)::text NOT LIKE '%secret_fixture_metadata%'),
  'safe projection excludes metadata, idempotency keys, and raw actor UUID fields'
);
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000156102","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_inventory_transactions(1)->'items') x
 WHERE x->>'actor_source'='Branch Admin' AND x->>'reason'='Pagination fixture'),'previously authorized Branch Admin movements remain readable as historical Branch Admin evidence');
RESET ROLE;

-- Existing ledger rows stay append-only and browser table mutation stays denied.
SELECT throws_ok(
  $$
    UPDATE public.inventory_transactions
    SET reason = 'Rewritten history'
    WHERE idempotency_key = '15610000-0000-4000-8000-000000000001'
  $$,
  '55000',
  NULL::text,
  'historical inventory transactions cannot be updated'
);

SELECT throws_ok(
  $$
    DELETE FROM public.inventory_transactions
    WHERE idempotency_key = '15610000-0000-4000-8000-000000000001'
  $$,
  '55000',
  NULL::text,
  'historical inventory transactions cannot be deleted'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.branch_inventory', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.branch_inventory', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.branch_inventory', 'DELETE')
  AND NOT has_table_privilege('authenticated', 'public.inventory_transactions', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.inventory_transactions', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.inventory_transactions', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.branch_inventory', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.inventory_transactions', 'INSERT'),
  'authenticated and anonymous browser roles retain no direct inventory mutation authority'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,
  'BA-6 remains compatible with two MR04 transfer tables'
);


RESET ROLE;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,reason,metadata,created_at)
VALUES('00000000-0000-0000-0000-000000156001','00000000-0000-0000-0000-000000156201','system_adjustment',1,-0.0001,0.9999,'test156-system','Trusted normalization','{"source":"inventory_finishing_semantics_correction","protected_internal":"hidden"}',(SELECT max(created_at)+interval '1 second' FROM public.inventory_transactions));
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000156102","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_inventory_transactions(1)->'items') x WHERE x->>'transaction_type'='system_adjustment' AND x->>'actor_source'='System'),'System source is projected in assigned branch');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_inventory_transactions(1)->'items') x WHERE x ? 'metadata' OR x ? 'performed_by'),'Branch System projection preserves safe keys');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
