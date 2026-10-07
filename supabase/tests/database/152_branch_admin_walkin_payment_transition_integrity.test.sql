BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT ok(
  to_regprocedure('public.enforce_branch_admin_walk_in_payment_transition_integrity()') IS NOT NULL,
  'BA-2 payment transition guard function exists'
);
SELECT is(
  (SELECT prosecdef FROM pg_catalog.pg_proc
   WHERE oid = to_regprocedure('public.enforce_branch_admin_walk_in_payment_transition_integrity()')),
  false,
  'payment transition guard is SECURITY INVOKER'
);
SELECT is(
  (SELECT proconfig FROM pg_catalog.pg_proc
   WHERE oid = to_regprocedure('public.enforce_branch_admin_walk_in_payment_transition_integrity()')),
  ARRAY['search_path=pg_catalog']::text[],
  'payment transition guard fixes search_path'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_trigger
   WHERE tgrelid = 'public.payments'::regclass
     AND tgname = 'enforce_branch_admin_walk_in_payment_transition_integrity'
     AND NOT tgisinternal
     AND (tgtype & 2) = 2
     AND (tgtype & 16) = 16
     AND (tgtype & 1) = 1),
  1::bigint,
  'enabled BEFORE UPDATE row trigger protects payments'
);
SELECT is(
  (SELECT tgenabled FROM pg_catalog.pg_trigger
   WHERE tgrelid = 'public.payments'::regclass
     AND tgname = 'enforce_branch_admin_walk_in_payment_transition_integrity'),
  'O'::"char",
  'payment transition trigger is enabled normally'
);
SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_proc AS function_record
   CROSS JOIN LATERAL pg_catalog.aclexplode(
     COALESCE(function_record.proacl, pg_catalog.acldefault('f', function_record.proowner))
   ) AS acl_record
   WHERE function_record.oid =
       to_regprocedure('public.enforce_branch_admin_walk_in_payment_transition_integrity()')
     AND acl_record.grantee = 0
     AND acl_record.privilege_type = 'EXECUTE'),
  0::bigint,
  'PUBLIC cannot directly execute the trigger function'
);
SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.enforce_branch_admin_walk_in_payment_transition_integrity()',
    'EXECUTE'
  ),
  'anon cannot directly execute the trigger function'
);
SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.enforce_branch_admin_walk_in_payment_transition_integrity()',
    'EXECUTE'
  ),
  'authenticated cannot directly execute the trigger function'
);
SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.enforce_branch_admin_walk_in_payment_transition_integrity()',
    'EXECUTE'
  ),
  'service_role cannot directly execute the trigger function'
);
SELECT is(
  (SELECT role_record.rolname
   FROM pg_catalog.pg_proc AS function_record
   JOIN pg_catalog.pg_roles AS role_record
     ON role_record.oid = function_record.proowner
   WHERE function_record.oid =
     to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)')),
  'swiftpress_registered_order_owner',
  'BA-2 RPC remains owned by the Registered-order owner'
);
SELECT ok(
  has_function_privilege(
    'swiftpress_registered_order_owner',
    'public.current_user_role()',
    'EXECUTE'
  ),
  'existing Registered-order owner helper execution remains available'
);
SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'minimal guard introduces no Table 41'
);

INSERT INTO public.branches(id, name, address, is_active) VALUES
  ('00000000-0000-0000-0000-000000152001', 'BA-2 Guard Branch A', '152 Main Street', true),
  ('00000000-0000-0000-0000-000000152002', 'BA-2 Guard Branch B', '152 Other Street', true)
ON CONFLICT (id) DO NOTHING;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000152001';

INSERT INTO auth.users(
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000152011',
  'authenticated', 'authenticated', 'ba2-guard-admin@example.invalid', '', now(),
  '{}', '{}', now(), now()
) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles(id, full_name, role, branch_id, is_active) VALUES (
  '00000000-0000-0000-0000-000000152011',
  'BA-2 Guard Admin', 'branch_admin',
  '00000000-0000-0000-0000-000000152001', true
) ON CONFLICT (id) DO UPDATE SET
  role = excluded.role,
  branch_id = excluded.branch_id,
  is_active = excluded.is_active;

INSERT INTO public.guest_sessions(
  id, branch_id, access_token_hash, status, submission_expires_at
) VALUES
  ('00000000-0000-0000-0000-000000152021', '00000000-0000-0000-0000-000000152001', 'BA2-GUARD-1', 'open', now() + interval '1 hour'),
  ('00000000-0000-0000-0000-000000152022', '00000000-0000-0000-0000-000000152001', 'BA2-GUARD-2', 'open', now() + interval '1 hour'),
  ('00000000-0000-0000-0000-000000152023', '00000000-0000-0000-0000-000000152001', 'BA2-GUARD-3', 'open', now() + interval '1 hour')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions(
  id, branch_id, guest_session_id, service_code, order_type, status,
  paper_size, quantity, total_pages, subtotal_amount, total_amount,
  calculation_snapshot, configuration_locked_at
) VALUES
  ('00000000-0000-0000-0000-000000152101', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152021', 'book_binding', 'walk_in', 'payment_pending', 'a4', 1, 1, 20, 20, '{}', now()),
  ('00000000-0000-0000-0000-000000152102', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152022', 'book_binding', 'walk_in', 'payment_pending', 'a4', 1, 1, 21, 21, '{}', now()),
  ('00000000-0000-0000-0000-000000152103', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152023', 'book_binding', 'walk_in', 'payment_pending', 'a4', 1, 1, 22, 22, '{}', now());

INSERT INTO public.orders(
  id, order_reference, submission_id, branch_id, guest_session_id,
  service_code, order_type, status, queue_lane, quantity, paper_size,
  total_pages, total_amount, customer_display_name_snapshot,
  service_display_name_snapshot, pricing_snapshot
) VALUES
  ('00000000-0000-0000-0000-000000152201', 'BA2-GUARD-CASH', '00000000-0000-0000-0000-000000152101', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152021', 'book_binding', 'walk_in', 'pending', 'standard', 1, 'a4', 1, 20, 'Walk-in Customer', 'Book Binding', '{}'),
  ('00000000-0000-0000-0000-000000152202', 'BA2-GUARD-ALT', '00000000-0000-0000-0000-000000152102', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152022', 'book_binding', 'walk_in', 'pending', 'standard', 1, 'a4', 1, 21, 'Walk-in Customer', 'Book Binding', '{}'),
  ('00000000-0000-0000-0000-000000152203', 'BA2-GUARD-ONLINE', '00000000-0000-0000-0000-000000152103', '00000000-0000-0000-0000-000000152001', '00000000-0000-0000-0000-000000152023', 'book_binding', 'walk_in', 'pending', 'standard', 1, 'a4', 1, 22, 'Walk-in Customer', 'Book Binding', '{}');

INSERT INTO public.payments(
  id, submission_id, order_id, branch_id, method, status, amount,
  provider, provider_reference, idempotency_key, metadata
) VALUES
  ('00000000-0000-0000-0000-000000152301', '00000000-0000-0000-0000-000000152101', '00000000-0000-0000-0000-000000152201', '00000000-0000-0000-0000-000000152001', 'cash', 'pending', 20, NULL, NULL, 'ba2-guard-cash', '{}'),
  ('00000000-0000-0000-0000-000000152303', '00000000-0000-0000-0000-000000152103', '00000000-0000-0000-0000-000000152203', '00000000-0000-0000-0000-000000152001', 'gcash_online', 'pending', 22, 'paymongo', 'pm_guard', 'ba2-guard-online', '{}');

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000152011","role":"authenticated"}',
  true
);

SELECT throws_ok(
  $$UPDATE public.payments SET method = 'gcash_counter' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment method'
);
SELECT throws_ok(
  $$UPDATE public.payments SET amount = 1 WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment amount'
);
SELECT throws_ok(
  $$UPDATE public.payments SET order_id = '00000000-0000-0000-0000-000000152202' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment order linkage'
);
SELECT throws_ok(
  $$UPDATE public.payments SET submission_id = '00000000-0000-0000-0000-000000152102' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment submission linkage'
);
SELECT throws_ok(
  $$UPDATE public.payments SET branch_id = '00000000-0000-0000-0000-000000152002' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment branch linkage'
);
SELECT throws_ok(
  $$UPDATE public.payments SET provider = 'other' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate provider'
);
SELECT throws_ok(
  $$UPDATE public.payments SET provider_reference = 'other-reference' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate provider reference'
);
SELECT throws_ok(
  $$UPDATE public.payments SET metadata = '{"changed":true}' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment metadata'
);
SELECT throws_ok(
  $$UPDATE public.payments SET created_at = created_at - interval '1 minute' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot mutate payment creation time'
);
SELECT throws_ok(
  $$UPDATE public.payments SET status = 'successful', paid_at = statement_timestamp() - interval '1 hour' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot set historical paid_at'
);
SELECT throws_ok(
  $$UPDATE public.payments SET status = 'successful', paid_at = clock_timestamp() + interval '1 hour' WHERE id = '00000000-0000-0000-0000-000000152301'$$,
  '55000', NULL, 'shared-owner surface cannot set future paid_at'
);
SELECT is(
  (SELECT row(status::text, paid_at IS NULL)::text FROM public.payments
   WHERE id = '00000000-0000-0000-0000-000000152301'),
  '(pending,t)',
  'rejected threats leave the eligible payment unchanged'
);

SET LOCAL ROLE authenticated;
SELECT is(
  public.confirm_branch_admin_walk_in_payment(
    '00000000-0000-0000-0000-000000152201'
  )->>'already_confirmed',
  'false',
  'legitimate Cash confirmation passes the transition guard'
);
SELECT is(
  public.confirm_branch_admin_walk_in_payment(
    '00000000-0000-0000-0000-000000152201'
  )->>'already_confirmed',
  'true',
  'idempotent repeat performs no prohibited payment update'
);
RESET ROLE;

SELECT lives_ok(
  $$UPDATE public.payments SET metadata = '{"outside_ba2_guard":true}' WHERE id = '00000000-0000-0000-0000-000000152303'$$,
  'gcash_online remains outside the BA-2 transition guard'
);
SELECT is(
  (SELECT metadata->>'outside_ba2_guard' FROM public.payments
   WHERE id = '00000000-0000-0000-0000-000000152303'),
  'true',
  'gcash_online update is not changed by the BA-2 guard'
);

SELECT * FROM finish();
ROLLBACK;
