BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- RLS AND POLICY CATALOG CONTRACT
-- ============================================================

SELECT ok(
  (
    SELECT relation_record.relrowsecurity
    FROM pg_catalog.pg_class AS relation_record
    WHERE relation_record.oid =
      'public.order_submissions'::regclass
  ),
  'order_submissions has Row Level Security enabled'
);

SELECT ok(
  NOT (
    SELECT relation_record.relforcerowsecurity
    FROM pg_catalog.pg_class AS relation_record
    WHERE relation_record.oid =
      'public.order_submissions'::regclass
  ),
  'order_submissions does not force Row Level Security'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_registered_customer_select_own'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'authenticated'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the authenticated own-row SELECT policy exists with its approved command and role'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%current_user_role()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%customer%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%order_type%registered%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%customer_id%current_profile_id()%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_registered_customer_select_own'
  ),
  'the SELECT predicate preserves customer role, Registered ownership, and trusted profile identity'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_insert_registered'
      AND policy_record.polcmd = 'a'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the protected-owner INSERT policy exists with its approved command and role'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%current_user_role()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%customer_id%current_profile_id()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%guest_session_id IS NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%branches%is_active%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%public_service_catalog%allows_registered_orders%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%status%draft%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%branch_locked_at IS NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%configuration_locked_at IS NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%expires_at IS NULL%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_insert_registered'
  ),
  'the INSERT predicate preserves trusted ownership, active dependencies, and safe initial state'
);

-- ============================================================
-- FUNCTION CONTRACT AND EXECUTION ACL
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.create_registered_customer_submission(uuid,text)'
  ) IS NOT NULL,
  'the Registered-Customer draft creator exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid = function_record.prolang
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid = function_record.proowner
    WHERE function_record.oid = to_regprocedure(
      'public.create_registered_customer_submission(uuid,text)'
    )
      AND function_record.pronargs = 2
      AND function_record.prorettype =
        'pg_catalog.uuid'::regtype
      AND language_record.lanname = 'plpgsql'
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = true
      AND owner_record.rolname =
        'swiftpress_function_owner'
      AND function_record.proconfig =
        ARRAY['search_path=pg_catalog']::text[]
  ),
  1::bigint,
  'the creator has the exact return, language, volatility, security, owner, and search-path contract'
);

SELECT is(
  pg_catalog.pg_get_function_identity_arguments(
    to_regprocedure(
      'public.create_registered_customer_submission(uuid,text)'
    )
  ),
  'p_branch_id uuid, p_service_code text',
  'the creator accepts only branch UUID and service code'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.create_registered_customer_submission(uuid,text)',
    'EXECUTE'
  ),
  'authenticated can execute the creator'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.create_registered_customer_submission(uuid,text)',
    'EXECUTE'
  ),
  'anon cannot execute the creator'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.create_registered_customer_submission(uuid,text)',
    'EXECUTE'
  ),
  'service_role receives no direct creator execution'
);

SELECT is(
  (
    SELECT count(*)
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
    WHERE function_record.oid = to_regprocedure(
      'public.create_registered_customer_submission(uuid,text)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  0::bigint,
  'PUBLIC cannot execute the creator'
);

-- ============================================================
-- FAIL-CLOSED BASE-TABLE AND OWNER PRIVILEGES
-- ============================================================

CREATE TEMP TABLE expected_application_tables_038 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_application_tables_038 (table_name)
VALUES
  ('branches'), ('profiles'), ('shop_settings'), ('services'),
  ('coverage_tiers'), ('photo_print_options'),
  ('finishing_options'), ('inventory_items'),
  ('document_print_rates'), ('book_binding_rates'),
  ('photo_print_rates'), ('finishing_rates'),
  ('tarpaulin_settings'), ('tarpaulin_sizes'),
  ('tarpaulin_materials'), ('tarpaulin_rates'),
  ('tarpaulin_addon_options'), ('tarpaulin_addon_rates'),
  ('etc_baselines'), ('guest_sessions'), ('order_submissions'),
  ('orders'), ('order_files'), ('submission_finishing_items'),
  ('submission_tarpaulin_details'),
  ('submission_tarpaulin_addons'), ('file_analyses'),
  ('file_page_analyses'), ('submission_cost_items'), ('payments'),
  ('queue_entries'), ('order_estimates'), ('order_status_history'),
  ('claim_tokens'), ('release_records'), ('notifications'),
  ('push_subscriptions'), ('branch_inventory'),
  ('inventory_usage_rules'), ('inventory_transactions');

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables_038 AS expected
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.nspname = 'public'
    JOIN pg_catalog.pg_class AS table_record
      ON table_record.relnamespace = namespace_record.oid
      AND table_record.relname = expected.table_name
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        table_record.relacl,
        pg_catalog.acldefault('r', table_record.relowner)
      )
    ) AS acl_record
    LEFT JOIN pg_catalog.pg_roles AS grantee_record
      ON grantee_record.oid = acl_record.grantee
    WHERE acl_record.grantee = 0
      OR grantee_record.rolname IN ('anon', 'authenticated')
  ),
  0::bigint,
  'PUBLIC, anon, and authenticated retain zero direct application-table ACL entries'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.column_privileges AS privilege_record
    JOIN expected_application_tables_038 AS expected
      ON expected.table_name = privilege_record.table_name
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.grantee IN (
        'PUBLIC', 'anon', 'authenticated'
      )
  ),
  0::bigint,
  'browser-facing roles retain zero application column privileges'
);

SELECT is(
  (
    SELECT array_agg(
      privilege_record.column_name::text
      ORDER BY privilege_record.column_name
    )
    FROM information_schema.column_privileges AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema = 'public'
      AND privilege_record.table_name = 'services'
      AND privilege_record.privilege_type = 'SELECT'
  ),
  ARRAY[
    'code', 'is_active'
  ]::text[],
  'the protected owner retains exactly the two historically approved service-table reads'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'code',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'allows_registered_orders',
    'SELECT'
  ),
  'the protected owner can read both creator-required public_service_catalog columns'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'TRIGGER'
  ),
  'the protected owner has no mutation or administrative privilege on public_service_catalog'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'id',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_id',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'customer_id',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'service_code',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'order_type',
    'INSERT'
  ),
  'the protected owner can insert every column required by the Registered-Customer creator'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'TRIGGER'
  ),
  'the protected owner has no table-level submission privilege'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.services',
    'UPDATE'
  ),
  'the protected owner receives no table-level service UPDATE privilege'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'the protected owner retains no CREATE on public'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
      AND rolcanlogin = false
      AND rolinherit = false
      AND rolsuper = false
      AND rolcreatedb = false
      AND rolcreaterole = false
      AND rolreplication = false
      AND rolbypassrls = false
  ),
  1::bigint,
  'the protected owner retains all seven restricted role attributes'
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
  'the protected owner has no unsafe persistent role membership'
);

-- ============================================================
-- ROLLBACK-SAFE BEHAVIORAL FIXTURES
-- ============================================================

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.services DISABLE TRIGGER USER;

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  (
    '00000000-0000-0000-0000-000000380001',
    'Draft Security Active Branch 038',
    'Draft Security Active Address 038',
    true
  ),
  (
    '00000000-0000-0000-0000-000000380002',
    'Draft Security Inactive Branch 038',
    'Draft Security Inactive Address 038',
    false
  );

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
)
VALUES
  ('00000000-0000-0000-0000-000000380101', 'authenticated', 'authenticated', 'customer-a-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000380102', 'authenticated', 'authenticated', 'customer-b-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000380103', 'authenticated', 'authenticated', 'branch-admin-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000380104', 'authenticated', 'authenticated', 'super-admin-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000380105', 'authenticated', 'authenticated', 'inactive-customer-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000380106', 'authenticated', 'authenticated', 'unprofiled-038@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now());

INSERT INTO public.profiles (
  id, full_name, role, branch_id, is_active
)
VALUES
  ('00000000-0000-0000-0000-000000380101', 'Customer A 038', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000380102', 'Customer B 038', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000380103', 'Branch Admin 038', 'branch_admin', '00000000-0000-0000-0000-000000380001', true),
  ('00000000-0000-0000-0000-000000380104', 'Super Admin 038', 'super_admin', NULL, true),
  ('00000000-0000-0000-0000-000000380105', 'Inactive Customer 038', 'customer', NULL, false);

INSERT INTO public.services (
  code, display_name, is_active, allows_registered_orders,
  allows_walk_in_orders, requires_afa, maximum_files,
  allowed_extensions, allowed_mime_types, queue_lane, estimate_mode
)
VALUES
  ('bw_print', 'Eligible B&W 038', true, true, true, true, 10, ARRAY['pdf'], ARRAY['application/pdf'], 'standard', 'queue_based'),
  ('photo_print', 'Inactive Photo 038', false, true, true, false, 10, ARRAY['jpg'], ARRAY['image/jpeg'], 'standard', 'queue_based'),
  ('book_binding', 'Ineligible Binding 038', true, false, true, true, 10, ARRAY['pdf'], ARRAY['application/pdf'], 'standard', 'queue_based')
ON CONFLICT (code)
DO UPDATE SET
  is_active = EXCLUDED.is_active,
  allows_registered_orders = EXCLUDED.allows_registered_orders;

-- ============================================================
-- SUCCESS, TRUSTED OWNERSHIP, AND SAFE DEFAULTS
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380101","role":"authenticated"}',
  true
);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.customer_a_submission_038',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000380001',
    'bw_print'
  )::text,
  true
);

RESET ROLE;

SELECT ok(
  pg_catalog.current_setting(
    'swiftpress_test.customer_a_submission_038'
  )::uuid IS NOT NULL,
  'Customer A receives one submission UUID'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
      AND submission_record.branch_id =
        '00000000-0000-0000-0000-000000380001'
      AND submission_record.customer_id =
        '00000000-0000-0000-0000-000000380101'
      AND submission_record.guest_session_id IS NULL
      AND submission_record.service_code = 'bw_print'
      AND submission_record.order_type = 'registered'
      AND submission_record.status = 'draft'
      AND submission_record.book_title_line_count = 0
      AND submission_record.book_name_count = 0
      AND submission_record.quantity = 1
      AND submission_record.total_pages IS NULL
      AND submission_record.subtotal_amount = 0
      AND submission_record.finishing_amount = 0
      AND submission_record.addon_amount = 0
      AND submission_record.total_amount = 0
      AND submission_record.calculation_snapshot = '{}'::jsonb
      AND submission_record.uses_provisional_configuration = false
      AND submission_record.branch_locked_at IS NULL
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.expires_at IS NULL
  ),
  1::bigint,
  'the creator derives Customer A ownership and preserves every safe draft default'
);

SELECT is(
  (
    SELECT count(*) FROM public.payments
    WHERE submission_id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
  ),
  0::bigint,
  'draft creation creates no payment'
);

SELECT is(
  (
    SELECT count(*) FROM public.orders
    WHERE submission_id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
  ),
  0::bigint,
  'draft creation creates no finalized order'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record
      ON order_record.id = queue_record.order_id
    WHERE order_record.submission_id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
  ),
  0::bigint,
  'draft creation creates no queue entry'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380102","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.customer_b_submission_038',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000380001',
    'bw_print'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  (
    SELECT customer_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.customer_b_submission_038'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000380102'::uuid,
  'Customer B can create only a Customer-B-owned draft'
);

-- ============================================================
-- AUTHORIZATION AND INPUT SQLSTATE CONTRACT
-- ============================================================

SELECT pg_catalog.set_config('request.jwt.claims', '', true);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'bw_print') $$,
  '42501', NULL::text,
  'missing usable identity fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380106","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'bw_print') $$,
  '42501', NULL::text,
  'an authenticated identity without a profile fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380105","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'bw_print') $$,
  '42501', NULL::text,
  'an inactive customer profile fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380103","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'bw_print') $$,
  '42501', NULL::text,
  'a Branch Admin cannot create a customer draft'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380104","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'bw_print') $$,
  '42501', NULL::text,
  'a Super Admin cannot create a customer draft'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission(NULL, 'bw_print') $$,
  '22004', NULL::text, 'NULL branch is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000389999', 'bw_print') $$,
  'P0002', NULL::text, 'missing branch is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380002', 'bw_print') $$,
  '55000', NULL::text, 'inactive branch is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', NULL) $$,
  '22004', NULL::text, 'NULL service is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', '   ') $$,
  '22023', NULL::text, 'blank service is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', ' bw_print ') $$,
  '22023', NULL::text, 'whitespace-padded service aliases are rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', E'\t') $$,
  '22023', NULL::text, 'tab-only service input is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', E'\tbw_print\n') $$,
  '22023', NULL::text, 'tab-and-newline-padded service input is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'missing_service') $$,
  'P0002', NULL::text, 'missing service is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'photo_print') $$,
  '55000', NULL::text, 'inactive service is rejected'
);
SELECT throws_ok(
  $$ SELECT public.create_registered_customer_submission('00000000-0000-0000-0000-000000380001', 'book_binding') $$,
  '55000', NULL::text, 'Registered-ineligible service is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      id, branch_id, customer_id, service_code, order_type
    ) VALUES (
      '00000000-0000-0000-0000-000000380999',
      '00000000-0000-0000-0000-000000380001',
      '00000000-0000-0000-0000-000000380101',
      'bw_print',
      'registered'
    )
  $$,
  '42501', NULL::text,
  'authenticated direct INSERT remains denied'
);

RESET ROLE;

-- ============================================================
-- OWN-ROW RLS BEHAVIOR WITH ROLLED-BACK TEST-ONLY SELECT
-- ============================================================

GRANT SELECT ON TABLE public.order_submissions TO authenticated;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT is(
  (
    SELECT count(*) FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
  ),
  1::bigint,
  'Customer A can see its own Registered draft through the RLS predicate'
);
SELECT is(
  (
    SELECT count(*) FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.customer_b_submission_038'
    )::uuid
  ),
  0::bigint,
  'Customer A cannot see Customer B draft'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000380102","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT is(
  (
    SELECT count(*) FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.customer_b_submission_038'
    )::uuid
  ),
  1::bigint,
  'Customer B can see its own Registered draft'
);
SELECT is(
  (
    SELECT count(*) FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.customer_a_submission_038'
    )::uuid
  ),
  0::bigint,
  'Customer B cannot see Customer A draft'
);
RESET ROLE;

SELECT * FROM finish();

ROLLBACK;
