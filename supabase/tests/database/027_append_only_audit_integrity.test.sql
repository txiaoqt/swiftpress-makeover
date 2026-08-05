BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION IDENTITY AND SECURITY CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure('public.prevent_update_delete()') IS NOT NULL,
  'prevent_update_delete function exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname = 'prevent_update_delete'
  ),
  1::bigint,
  'prevent_update_delete has exactly one function identity and no overloads'
);

SELECT is(
  (
    SELECT function_record.pronargs
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  0::smallint,
  'prevent_update_delete has no formal arguments'
);

SELECT is(
  (
    SELECT function_record.prorettype
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  'pg_catalog.trigger'::regtype::oid,
  'prevent_update_delete returns trigger'
);

SELECT is(
  (
    SELECT language_record.lanname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid = function_record.prolang
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  'plpgsql'::text,
  'prevent_update_delete uses plpgsql'
);

SELECT is(
  (
    SELECT owner_record.rolname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid = function_record.proowner
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  'swiftpress_function_owner'::text,
  'prevent_update_delete is owned by swiftpress_function_owner'
);

SELECT is(
  (
    SELECT function_record.prosecdef
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  false,
  'prevent_update_delete is SECURITY INVOKER because it needs no elevated data access'
);

SELECT is(
  (
    SELECT function_record.proconfig
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'prevent_update_delete has the exact approved safe search_path'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault(
          'f',
          function_record.proowner
        )
      )
    ) AS acl_record
    WHERE function_record.oid =
      to_regprocedure('public.prevent_update_delete()')
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute prevent_update_delete'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.prevent_update_delete()',
    'EXECUTE'
  ),
  'anon cannot execute prevent_update_delete directly'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.prevent_update_delete()',
    'EXECUTE'
  ),
  'authenticated cannot execute prevent_update_delete directly'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.prevent_update_delete()',
    'EXECUTE'
  ),
  'service_role cannot execute prevent_update_delete directly'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_function_owner',
    'public.prevent_update_delete()',
    'EXECUTE'
  ),
  'swiftpress_function_owner retains owner execution privilege'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'function owner does not retain CREATE on the public schema'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid = membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid = membership_record.member
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'swiftpress_function_owner has no unsafe persistent role members'
);

-- ============================================================
-- EXACT APPEND-ONLY TRIGGER CONTRACT
-- ============================================================

CREATE TEMP VIEW append_only_trigger_catalog AS
SELECT
  trigger_record.tgname,
  trigger_record.tgrelid,
  trigger_record.tgfoid,
  trigger_record.tgtype,
  trigger_record.tgenabled,
  trigger_record.tgisinternal,
  trigger_record.tgconstraint,
  trigger_record.tgnargs,
  trigger_record.tgqual
FROM pg_catalog.pg_trigger AS trigger_record
WHERE trigger_record.tgname =
    'prevent_append_only_mutation'
  AND trigger_record.tgrelid IN (
    'public.order_status_history'::regclass,
    'public.release_records'::regclass,
    'public.inventory_transactions'::regclass
  );

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog
  ),
  3::bigint,
  'exactly three approved append-only triggers exist'
);

SELECT is(
  (
    SELECT array_agg(
      table_record.relname::text
      ORDER BY table_record.relname
    )
    FROM append_only_trigger_catalog AS trigger_record
    JOIN pg_catalog.pg_class AS table_record
      ON table_record.oid = trigger_record.tgrelid
  ),
  ARRAY[
    'inventory_transactions',
    'order_status_history',
    'release_records'
  ]::text[],
  'append-only triggers are attached to exactly the three fully append-only tables'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgfoid =
      to_regprocedure('public.prevent_update_delete()')
  ),
  3::bigint,
  'all append-only triggers execute prevent_update_delete'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgtype = 27
  ),
  3::bigint,
  'all append-only triggers are BEFORE UPDATE OR DELETE FOR EACH ROW'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgenabled = 'O'
  ),
  3::bigint,
  'all append-only triggers are enabled normally'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgisinternal = false
  ),
  3::bigint,
  'all append-only triggers are user-defined'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgconstraint = 0::oid
  ),
  3::bigint,
  'all append-only triggers are non-constraint triggers'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgnargs = 0::smallint
  ),
  3::bigint,
  'all append-only triggers pass no arguments'
);

SELECT is(
  (
    SELECT count(*)
    FROM append_only_trigger_catalog AS trigger_record
    WHERE trigger_record.tgqual IS NULL
  ),
  3::bigint,
  'all append-only triggers have no row-filtering WHEN clause'
);

SELECT is(
  (
    SELECT array_agg(
      trigger_record.tgname::text
      ORDER BY table_record.relname
    )
    FROM append_only_trigger_catalog AS trigger_record
    JOIN pg_catalog.pg_class AS table_record
      ON table_record.oid = trigger_record.tgrelid
  ),
  ARRAY[
    'prevent_append_only_mutation',
    'prevent_append_only_mutation',
    'prevent_append_only_mutation'
  ]::text[],
  'all three tables use the exact approved trigger name'
);

-- ============================================================
-- DURABLE FIXTURE MODE
--
-- USER triggers on prerequisite tables are disabled only inside
-- this rolled-back transaction.
--
-- On the three target tables, all USER triggers are disabled and
-- then the exact append-only trigger is re-enabled. This keeps
-- the test durable when later approved workflow or validation
-- triggers are added while preserving the object under test.
--
-- PostgreSQL internal foreign-key triggers remain enabled.
-- ============================================================

ALTER TABLE public.branches
  DISABLE TRIGGER USER;

ALTER TABLE public.profiles
  DISABLE TRIGGER USER;

ALTER TABLE public.services
  DISABLE TRIGGER USER;

ALTER TABLE public.inventory_items
  DISABLE TRIGGER USER;

ALTER TABLE public.order_submissions
  DISABLE TRIGGER USER;

ALTER TABLE public.orders
  DISABLE TRIGGER USER;

ALTER TABLE public.order_status_history
  DISABLE TRIGGER USER;

ALTER TABLE public.order_status_history
  ENABLE TRIGGER prevent_append_only_mutation;

ALTER TABLE public.release_records
  DISABLE TRIGGER USER;

ALTER TABLE public.release_records
  ENABLE TRIGGER prevent_append_only_mutation;

ALTER TABLE public.inventory_transactions
  DISABLE TRIGGER USER;

ALTER TABLE public.inventory_transactions
  ENABLE TRIGGER prevent_append_only_mutation;

-- ============================================================
-- CONFLICT-SAFE PREREQUISITE FIXTURES
-- ============================================================

INSERT INTO public.services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
)
VALUES (
  'bw_print',
  'B&W Print',
  true,
  true,
  true,
  10,
  ARRAY['pdf'],
  ARRAY['application/pdf'],
  'standard',
  'queue_based'
)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000270001',
  'Append Only Integrity Branch 027',
  'Append Only Integrity Address 027',
  true
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000270002',
    'authenticated',
    'authenticated',
    'swiftpress-append-customer-027@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000270003',
    'authenticated',
    'authenticated',
    'swiftpress-append-admin-027@example.invalid',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000270002',
    'Append Only Customer 027',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000270003',
    'Append Only Branch Admin 027',
    'branch_admin',
    '00000000-0000-0000-0000-000000270001',
    true
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.inventory_items (
  id,
  code,
  display_name,
  category,
  base_unit,
  reporting_unit,
  units_per_reporting_unit,
  default_minimum_threshold,
  is_active,
  is_provisional
)
VALUES (
  '00000000-0000-0000-0000-000000270101',
  'append_only_item_027',
  'Append Only Item 027',
  'structural_test',
  'piece',
  NULL,
  1.0000,
  1.0000,
  true,
  false
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  status,
  paper_size,
  quantity,
  total_pages,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount,
  calculation_snapshot,
  branch_locked_at,
  configuration_locked_at
)
VALUES (
  '00000000-0000-0000-0000-000000270201',
  '00000000-0000-0000-0000-000000270001',
  '00000000-0000-0000-0000-000000270002',
  NULL,
  'bw_print',
  'registered',
  'converted',
  'a4',
  1,
  2,
  20.00,
  0.00,
  0.00,
  20.00,
  '{"source":"append_only_integrity_test_027"}'::jsonb,
  '2026-03-01 00:00:00+00',
  '2026-03-01 00:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.orders (
  id,
  order_reference,
  submission_id,
  branch_id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  status,
  queue_lane,
  quantity,
  paper_size,
  total_pages,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  pricing_snapshot,
  confirmed_at,
  processing_started_at,
  ready_at,
  completed_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000270301',
  'APPEND-ONLY-ORDER-027-001',
  '00000000-0000-0000-0000-000000270201',
  '00000000-0000-0000-0000-000000270001',
  '00000000-0000-0000-0000-000000270002',
  NULL,
  'bw_print',
  'registered',
  'completed',
  'standard',
  1,
  'a4',
  2,
  20.00,
  'Append Only Customer 027',
  'B&W Print',
  '{"source":"append_only_integrity_test_027"}'::jsonb,
  '2026-03-01 01:00:00+00',
  '2026-03-01 02:00:00+00',
  '2026-03-01 03:00:00+00',
  '2026-03-01 04:00:00+00',
  '2026-03-01 00:00:00+00',
  '2026-03-01 04:00:00+00'
)
ON CONFLICT (id) DO NOTHING;

SELECT is(
  (
    SELECT count(*)
    FROM public.orders
    WHERE id =
        '00000000-0000-0000-0000-000000270301'
      AND status = 'completed'
      AND branch_id =
        '00000000-0000-0000-0000-000000270001'
      AND customer_id =
        '00000000-0000-0000-0000-000000270002'
  ),
  1::bigint,
  'shared order prerequisite matches the required completed-order contract'
);

-- ============================================================
-- VALID APPEND INSERTS
-- ============================================================

INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  actor_type,
  changed_by,
  reason,
  changed_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000270301',
    'confirmed',
    'processing',
    'admin',
    '00000000-0000-0000-0000-000000270003',
    'append_only_status_processing_027',
    '2026-03-01 02:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000270301',
    'processing',
    'ready_for_claiming',
    'admin',
    '00000000-0000-0000-0000-000000270003',
    'append_only_status_ready_027',
    '2026-03-01 03:00:00+00'
  );

INSERT INTO public.release_records (
  order_id,
  branch_id,
  action_type,
  verification_method,
  performed_by,
  order_reference_snapshot,
  customer_display_name_snapshot,
  order_type_snapshot,
  token_fingerprint,
  metadata,
  occurred_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000270301',
    '00000000-0000-0000-0000-000000270001',
    'order_released',
    'qr_scan',
    '00000000-0000-0000-0000-000000270003',
    'APPEND-ONLY-ORDER-027-001',
    'Append Only Customer 027',
    'registered',
    'append_only_release_fingerprint_027_001',
    '{"source":"append_only_integrity_test_027","sequence":1}'::jsonb,
    '2026-03-01 04:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000270301',
    '00000000-0000-0000-0000-000000270001',
    'token_regenerated',
    NULL,
    '00000000-0000-0000-0000-000000270003',
    'APPEND-ONLY-ORDER-027-001',
    'Append Only Customer 027',
    'registered',
    'append_only_release_fingerprint_027_002',
    '{"source":"append_only_integrity_test_027","sequence":2}'::jsonb,
    '2026-03-01 04:05:00+00'
  );

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key,
  reason,
  metadata,
  created_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000270001',
    '00000000-0000-0000-0000-000000270101',
    'manual_restock',
    5.0000,
    0.0000,
    5.0000,
    '00000000-0000-0000-0000-000000270003',
    'append-only-inventory-027-001',
    'append_only_inventory_restock_027',
    '{"source":"append_only_integrity_test_027","sequence":1}'::jsonb,
    '2026-03-01 05:00:00+00'
  ),
  (
    '00000000-0000-0000-0000-000000270001',
    '00000000-0000-0000-0000-000000270101',
    'manual_adjustment',
    -1.0000,
    5.0000,
    4.0000,
    '00000000-0000-0000-0000-000000270003',
    'append-only-inventory-027-002',
    'append_only_inventory_adjustment_027',
    '{"source":"append_only_integrity_test_027","sequence":2}'::jsonb,
    '2026-03-01 05:05:00+00'
  );

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  ),
  2::bigint,
  'append-only protection still allows new status-history rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  ),
  2::bigint,
  'append-only protection still allows new release-record rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key LIKE
      'append-only-inventory-027-%'
  ),
  2::bigint,
  'append-only protection still allows new inventory-transaction rows'
);

-- ============================================================
-- MULTI-ROW UPDATE AND DELETE REJECTION
-- ============================================================

SELECT throws_ok(
  $$
    UPDATE public.order_status_history
    SET reason = 'forbidden_status_mutation_027'
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  $$,
  '55000',
  'SwiftPress append-only table public.order_status_history does not allow UPDATE operations',
  'multi-row status-history updates are rejected'
);

SELECT throws_ok(
  $$
    DELETE FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  $$,
  '55000',
  'SwiftPress append-only table public.order_status_history does not allow DELETE operations',
  'multi-row status-history deletes are rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.release_records
    SET metadata = '{"forbidden":true}'::jsonb
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  $$,
  '55000',
  'SwiftPress append-only table public.release_records does not allow UPDATE operations',
  'multi-row release-record updates are rejected'
);

SELECT throws_ok(
  $$
    DELETE FROM public.release_records
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  $$,
  '55000',
  'SwiftPress append-only table public.release_records does not allow DELETE operations',
  'multi-row release-record deletes are rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.inventory_transactions
    SET reason = 'forbidden_inventory_mutation_027'
    WHERE idempotency_key LIKE
      'append-only-inventory-027-%'
  $$,
  '55000',
  'SwiftPress append-only table public.inventory_transactions does not allow UPDATE operations',
  'multi-row inventory-transaction updates are rejected'
);

SELECT throws_ok(
  $$
    DELETE FROM public.inventory_transactions
    WHERE idempotency_key LIKE
      'append-only-inventory-027-%'
  $$,
  '55000',
  'SwiftPress append-only table public.inventory_transactions does not allow DELETE operations',
  'multi-row inventory-transaction deletes are rejected'
);

-- ============================================================
-- FAILED STATEMENTS LEAVE EVERY ROW UNCHANGED
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id =
        '00000000-0000-0000-0000-000000270301'
      AND reason IN (
        'append_only_status_processing_027',
        'append_only_status_ready_027'
      )
  ),
  2::bigint,
  'failed status-history mutations preserve both original rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
        '00000000-0000-0000-0000-000000270301'
      AND metadata->>'source' =
        'append_only_integrity_test_027'
      AND NOT (metadata ? 'forbidden')
  ),
  2::bigint,
  'failed release-record mutations preserve both original rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key LIKE
        'append-only-inventory-027-%'
      AND reason IN (
        'append_only_inventory_restock_027',
        'append_only_inventory_adjustment_027'
      )
      AND quantity_after IN (5.0000, 4.0000)
  ),
  2::bigint,
  'failed inventory-ledger mutations preserve both original rows'
);

-- ============================================================
-- NEW APPENDS REMAIN POSSIBLE AFTER REJECTED MUTATIONS
-- ============================================================

INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  actor_type,
  changed_by,
  reason,
  changed_at
)
VALUES (
  '00000000-0000-0000-0000-000000270301',
  'ready_for_claiming',
  'completed',
  'admin',
  '00000000-0000-0000-0000-000000270003',
  'append_only_status_completed_027',
  '2026-03-01 04:00:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_status_history
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  ),
  3::bigint,
  'status history remains appendable after rejected mutations'
);

INSERT INTO public.release_records (
  order_id,
  branch_id,
  action_type,
  verification_method,
  performed_by,
  order_reference_snapshot,
  customer_display_name_snapshot,
  order_type_snapshot,
  token_fingerprint,
  metadata,
  occurred_at
)
VALUES (
  '00000000-0000-0000-0000-000000270301',
  '00000000-0000-0000-0000-000000270001',
  'token_regenerated',
  NULL,
  '00000000-0000-0000-0000-000000270003',
  'APPEND-ONLY-ORDER-027-001',
  'Append Only Customer 027',
  'registered',
  'append_only_release_fingerprint_027_003',
  '{"source":"append_only_integrity_test_027","sequence":3}'::jsonb,
  '2026-03-01 04:10:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.release_records
    WHERE order_id =
      '00000000-0000-0000-0000-000000270301'
  ),
  3::bigint,
  'release records remain appendable after rejected mutations'
);

INSERT INTO public.inventory_transactions (
  branch_id,
  inventory_item_id,
  transaction_type,
  quantity_delta,
  quantity_before,
  quantity_after,
  performed_by,
  idempotency_key,
  reason,
  metadata,
  created_at
)
VALUES (
  '00000000-0000-0000-0000-000000270001',
  '00000000-0000-0000-0000-000000270101',
  'manual_adjustment',
  1.0000,
  4.0000,
  5.0000,
  '00000000-0000-0000-0000-000000270003',
  'append-only-inventory-027-003',
  'append_only_inventory_adjustment_after_rejection_027',
  '{"source":"append_only_integrity_test_027","sequence":3}'::jsonb,
  '2026-03-01 05:10:00+00'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_transactions
    WHERE idempotency_key LIKE
      'append-only-inventory-027-%'
  ),
  3::bigint,
  'inventory transactions remain appendable after rejected mutations'
);

SELECT * FROM finish();

ROLLBACK;