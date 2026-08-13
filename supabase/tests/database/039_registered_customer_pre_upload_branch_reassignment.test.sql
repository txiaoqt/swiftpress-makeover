BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION CATALOG AND EXECUTION ACL
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.change_registered_customer_submission_branch(uuid,uuid)'
  ) IS NOT NULL,
  'the pre-upload Registered-Customer branch reassignment function exists'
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
      'public.change_registered_customer_submission_branch(uuid,uuid)'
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
  'the function has the exact return, language, volatility, security, owner, and search-path contract'
);

SELECT is(
  pg_catalog.pg_get_function_identity_arguments(
    to_regprocedure(
      'public.change_registered_customer_submission_branch(uuid,uuid)'
    )
  ),
  'p_submission_id uuid, p_branch_id uuid',
  'the function accepts only submission UUID and target branch UUID'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.change_registered_customer_submission_branch(uuid,uuid)',
    'EXECUTE'
  ),
  'authenticated can execute the branch reassignment function'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.change_registered_customer_submission_branch(uuid,uuid)',
    'EXECUTE'
  ),
  'anon cannot execute the branch reassignment function'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.change_registered_customer_submission_branch(uuid,uuid)',
    'EXECUTE'
  ),
  'service_role receives no direct execution grant'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid = to_regprocedure(
      'public.change_registered_customer_submission_branch(uuid,uuid)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  0::bigint,
  'PUBLIC cannot execute the branch reassignment function'
);

SELECT ok(
  (
    SELECT pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%FOR UPDATE%'
      AND pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%submission_record.status =%draft%'
      AND pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%submission_record.branch_locked_at IS NULL%'
      AND pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%submission_record.configuration_locked_at IS NULL%'
      AND pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%submission_record.branch_id = v_current_branch_id%'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.change_registered_customer_submission_branch(uuid,uuid)'
    )
  ),
  'the function locks the target branch and retains a final concurrency guard on the submission state'
);

-- ============================================================
-- RLS POLICY CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_select_registered_customer'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the protected-owner Registered-Customer SELECT policy exists'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%current_user_role()%customer%'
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
        'order_submissions_protected_owner_select_registered_customer'
  ),
  'the SELECT policy derives exact customer role and Registered ownership from trusted helpers'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_update_pre_upload_branch'
      AND policy_record.polcmd = 'w'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the protected-owner pre-upload branch UPDATE policy exists'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%current_user_role()%customer%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%customer_id%current_profile_id()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%order_type%registered%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%status%draft%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%branch_locked_at IS NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%configuration_locked_at IS NULL%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_update_pre_upload_branch'
  ),
  'the UPDATE USING predicate preserves ownership and mutable draft lifecycle checks'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%current_user_role()%customer%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%customer_id%current_profile_id()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%order_type%registered%'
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
      ) LIKE '%branches%branch_id%is_active%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_update_pre_upload_branch'
  ),
  'the UPDATE WITH CHECK predicate preserves lifecycle state and requires an active resulting branch'
);

-- ============================================================
-- LEAST-PRIVILEGE OWNER AND BROWSER CONTRACT
-- ============================================================

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'id',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_id',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'status',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_locked_at',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'configuration_locked_at',
    'SELECT'
  ),
  'the protected owner has every required submission SELECT-column capability'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_id',
    'UPDATE'
  ),
  'the protected owner can update order_submissions.branch_id'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'UPDATE'
  ),
  'the protected owner has no table-level submission SELECT or UPDATE'
);

CREATE TEMP TABLE expected_application_tables_039 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_application_tables_039 (table_name)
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
    FROM expected_application_tables_039 AS expected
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
    JOIN expected_application_tables_039 AS expected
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
    '00000000-0000-0000-0000-000000390001',
    'Branch Reassignment A 039',
    'Branch Reassignment Address A 039',
    true
  ),
  (
    '00000000-0000-0000-0000-000000390002',
    'Branch Reassignment B 039',
    'Branch Reassignment Address B 039',
    true
  ),
  (
    '00000000-0000-0000-0000-000000390003',
    'Branch Reassignment Inactive 039',
    'Branch Reassignment Inactive Address 039',
    false
  );

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
)
VALUES
  ('00000000-0000-0000-0000-000000390101', 'authenticated', 'authenticated', 'customer-a-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000390102', 'authenticated', 'authenticated', 'customer-b-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000390103', 'authenticated', 'authenticated', 'branch-admin-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000390104', 'authenticated', 'authenticated', 'super-admin-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000390105', 'authenticated', 'authenticated', 'inactive-customer-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now()),
  ('00000000-0000-0000-0000-000000390106', 'authenticated', 'authenticated', 'unprofiled-039@example.invalid', '', now(), '{"provider":"email"}', '{}'::jsonb, now(), now());

INSERT INTO public.profiles (
  id, full_name, role, branch_id, is_active
)
VALUES
  ('00000000-0000-0000-0000-000000390101', 'Customer A 039', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000390102', 'Customer B 039', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000390103', 'Branch Admin 039', 'branch_admin', '00000000-0000-0000-0000-000000390001', true),
  ('00000000-0000-0000-0000-000000390104', 'Super Admin 039', 'super_admin', NULL, true),
  ('00000000-0000-0000-0000-000000390105', 'Inactive Customer 039', 'customer', NULL, false);

INSERT INTO public.services (
  code, display_name, is_active, allows_registered_orders,
  allows_walk_in_orders, requires_afa, maximum_files,
  allowed_extensions, allowed_mime_types, queue_lane, estimate_mode
)
VALUES (
  'bw_print', 'Eligible B&W 039', true, true, true, true, 10,
  ARRAY['pdf'], ARRAY['application/pdf'], 'standard', 'queue_based'
)
ON CONFLICT (code)
DO UPDATE SET
  is_active = EXCLUDED.is_active,
  allows_registered_orders = EXCLUDED.allows_registered_orders;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390101","role":"authenticated"}',
  true
);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.mutable_submission_039',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000390001',
    'bw_print'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress_test.branch_locked_submission_039',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000390001',
    'bw_print'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress_test.configuration_locked_submission_039',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000390001',
    'bw_print'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress_test.non_draft_submission_039',
  public.create_registered_customer_submission(
    '00000000-0000-0000-0000-000000390001',
    'bw_print'
  )::text,
  true
);

RESET ROLE;

UPDATE public.order_submissions
SET branch_locked_at = now()
WHERE id = pg_catalog.current_setting(
  'swiftpress_test.branch_locked_submission_039'
)::uuid;

UPDATE public.order_submissions
SET configuration_locked_at = now()
WHERE id = pg_catalog.current_setting(
  'swiftpress_test.configuration_locked_submission_039'
)::uuid;

UPDATE public.order_submissions
SET status = 'processing'
WHERE id = pg_catalog.current_setting(
  'swiftpress_test.non_draft_submission_039'
)::uuid;

CREATE TEMP TABLE mutable_submission_snapshot_039 (
  snapshot jsonb NOT NULL
) ON COMMIT DROP;

INSERT INTO mutable_submission_snapshot_039 (snapshot)
SELECT to_jsonb(submission_record) - 'branch_id' - 'updated_at'
FROM public.order_submissions AS submission_record
WHERE submission_record.id = pg_catalog.current_setting(
  'swiftpress_test.mutable_submission_039'
)::uuid;

-- ============================================================
-- SUCCESS, SAME-BRANCH, OWNERSHIP, AND FIELD INTEGRITY
-- ============================================================

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.changed_submission_039',
  public.change_registered_customer_submission_branch(
    pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid,
    '00000000-0000-0000-0000-000000390002'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  pg_catalog.current_setting(
    'swiftpress_test.changed_submission_039'
  )::uuid,
  pg_catalog.current_setting(
    'swiftpress_test.mutable_submission_039'
  )::uuid,
  'Customer A receives the same submission UUID after branch reassignment'
);

SELECT is(
  (
    SELECT branch_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000390002'::uuid,
  'Customer A own mutable draft persists active Branch B'
);

SELECT is(
  (
    SELECT to_jsonb(submission_record) - 'branch_id' - 'updated_at'
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid
  ),
  (
    SELECT snapshot
    FROM mutable_submission_snapshot_039
  ),
  'successful reassignment changes no field other than branch_id and database-maintained updated_at'
);

CREATE TEMP TABLE same_branch_snapshot_039 (
  snapshot jsonb NOT NULL
) ON COMMIT DROP;

INSERT INTO same_branch_snapshot_039 (snapshot)
SELECT to_jsonb(submission_record)
FROM public.order_submissions AS submission_record
WHERE submission_record.id = pg_catalog.current_setting(
  'swiftpress_test.mutable_submission_039'
)::uuid;

SET LOCAL ROLE authenticated;

SELECT is(
  public.change_registered_customer_submission_branch(
    pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid,
    '00000000-0000-0000-0000-000000390002'
  ),
  pg_catalog.current_setting(
    'swiftpress_test.mutable_submission_039'
  )::uuid,
  'targeting the already-selected active branch returns the same UUID'
);

RESET ROLE;

SELECT is(
  (
    SELECT to_jsonb(submission_record)
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid
  ),
  (
    SELECT snapshot
    FROM same_branch_snapshot_039
  ),
  'same-branch success does not mutate submission state'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390102","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.mutable_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000390001'
    )
  $$,
  'P0002', NULL::text,
  'Customer B receives the same not-found result for Customer A draft'
);

RESET ROLE;

SELECT is(
  (
    SELECT branch_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000390002'::uuid,
  'Customer B cannot change Customer A branch'
);

-- ============================================================
-- AUTHORIZATION, INPUT, TARGET, AND LIFECYCLE SQLSTATES
-- ============================================================

SELECT pg_catalog.set_config('request.jwt.claims', '', true);
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  '42501', NULL::text, 'missing usable identity fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390106","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  '42501', NULL::text, 'an authenticated identity without a profile fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390105","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  '42501', NULL::text, 'an inactive customer profile fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390103","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  '42501', NULL::text, 'a Branch Admin cannot change a customer draft branch'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390104","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  '42501', NULL::text, 'a Super Admin cannot change a customer draft branch'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000390101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch(NULL, '00000000-0000-0000-0000-000000390001') $$,
  '22004', NULL::text, 'NULL submission identifier is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.mutable_submission_039'
      )::uuid,
      NULL
    )
  $$,
  '22004', NULL::text, 'NULL target branch identifier is rejected'
);

SELECT throws_ok(
  $$ SELECT public.change_registered_customer_submission_branch('00000000-0000-0000-0000-000000399999', '00000000-0000-0000-0000-000000390001') $$,
  'P0002', NULL::text, 'a missing submission is rejected without disclosure'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.mutable_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000399998'
    )
  $$,
  'P0002', NULL::text, 'a missing target branch is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.mutable_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000390003'
    )
  $$,
  '55000', NULL::text, 'an inactive target branch is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.branch_locked_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000390002'
    )
  $$,
  '55000', NULL::text, 'a branch-locked draft is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.configuration_locked_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000390002'
    )
  $$,
  '55000', NULL::text, 'a configuration-locked draft is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      pg_catalog.current_setting(
        'swiftpress_test.non_draft_submission_039'
      )::uuid,
      '00000000-0000-0000-0000-000000390002'
    )
  $$,
  '55000', NULL::text, 'a non-draft submission is rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.order_submissions
    SET branch_id = '00000000-0000-0000-0000-000000390001'
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.mutable_submission_039'
    )::uuid
  $$,
  '42501', NULL::text,
  'authenticated direct submission UPDATE remains denied'
);

RESET ROLE;

SELECT is(
  (
    SELECT branch_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.branch_locked_submission_039'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000390001'::uuid,
  'a rejected branch-locked draft retains its original branch'
);

SELECT is(
  (
    SELECT branch_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.configuration_locked_submission_039'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000390001'::uuid,
  'a rejected configuration-locked draft retains its original branch'
);

SELECT is(
  (
    SELECT branch_id
    FROM public.order_submissions
    WHERE id = pg_catalog.current_setting(
      'swiftpress_test.non_draft_submission_039'
    )::uuid
  ),
  '00000000-0000-0000-0000-000000390001'::uuid,
  'a rejected non-draft submission retains its original branch'
);

SELECT * FROM finish();

ROLLBACK;
