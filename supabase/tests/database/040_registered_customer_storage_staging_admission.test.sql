BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SELECT plan(36);

-- ============================================================
-- FUNCTION CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  1::bigint,
  'the Registered-Customer Storage staging helper exists exactly once'
);

SELECT ok(
  (
    SELECT
      prorettype = 'boolean'::regtype
      AND pronargs = 1
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'the staging helper accepts one text argument and returns boolean'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(proowner)
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'swiftpress_function_owner',
  'the staging helper is owned by the protected function owner'
);

SELECT ok(
  (
    SELECT prosecdef AND provolatile = 's'
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'the staging helper is STABLE SECURITY DEFINER'
);

SELECT ok(
  (
    SELECT
      'search_path=pg_catalog' = ANY(
        COALESCE(proconfig, ARRAY[]::text[])
      )
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'the staging helper uses search_path=pg_catalog'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  ),
  'authenticated can execute the staging helper'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  ),
  'anon cannot execute the staging helper'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  ),
  'service_role receives no direct staging-helper execution grant'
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
      'public.can_stage_registered_customer_storage_object(text)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  0::bigint,
  'PUBLIC cannot execute the staging helper'
);

-- ============================================================
-- STORAGE POLICY CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_stage_order_file'
      AND policy_record.polcmd = 'a'
      AND policy_record.polroles = ARRAY[
        'authenticated'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the authenticated order-files INSERT staging policy exists'
);

SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%bucket_id%order-files%'
      AND pg_catalog.pg_get_expr(
        policy_record.polwithcheck,
        policy_record.polrelid
      ) LIKE '%can_stage_registered_customer_storage_object(name)%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_stage_order_file'
  ),
  'the Storage INSERT policy binds the private bucket to the staging helper'
);

SELECT ok(
  (
    SELECT relrowsecurity
    FROM pg_catalog.pg_class
    WHERE oid = 'storage.objects'::regclass
  ),
  'storage.objects remains protected by Row Level Security'
);

-- ============================================================
-- LEAST-PRIVILEGE OWNER CONTRACT
-- ============================================================

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'service_code',
    'SELECT'
  ),
  'the protected owner can read only the newly required submission service code'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'maximum_files',
    'SELECT'
  ),
  'the protected owner can read the safe service maximum-file limit'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.public_service_catalog',
    'SELECT'
  ),
  'new Storage admission dependencies remain column-level rather than table-level'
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
-- ROLLBACK-SAFE FIXTURES
-- ============================================================

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.services DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;

INSERT INTO public.branches (
  id, name, address, is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000400001',
    'Storage Active Branch 040',
    'Storage Active Address 040',
    true
  ),
  (
    '00000000-0000-0000-0000-000000400002',
    'Storage Inactive Branch 040',
    'Storage Inactive Address 040',
    false
  );

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000400101',
    'authenticated',
    'authenticated',
    'storage-customer-a-040@example.invalid',
    '',
    now(),
    '{"provider":"email"}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000400102',
    'authenticated',
    'authenticated',
    'storage-customer-b-040@example.invalid',
    '',
    now(),
    '{"provider":"email"}'::jsonb,
    '{}'::jsonb,
    now(),
    now()
  );

INSERT INTO public.profiles (
  id, full_name, role, branch_id, is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000400101',
    'Storage Customer A 040',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000400102',
    'Storage Customer B 040',
    'customer',
    NULL,
    true
  );

INSERT INTO public.services (
  code,
  display_name,
  is_active,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
)
VALUES
  (
    'bw_print',
    'Storage Eligible B&W 040',
    true,
    true,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf','docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based'
  ),
  (
    'photo_print',
    'Storage Inactive Photo 040',
    false,
    true,
    true,
    false,
    10,
    104857600,
    ARRAY['jpg','jpeg','png'],
    ARRAY['image/jpeg','image/png'],
    'standard',
    'queue_based'
  ),
  (
    'book_binding',
    'Storage Ineligible Binding 040',
    true,
    false,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf','docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based'
  )
ON CONFLICT (code)
DO UPDATE SET
  display_name = EXCLUDED.display_name,
  is_active = EXCLUDED.is_active,
  allows_registered_orders =
    EXCLUDED.allows_registered_orders,
  allows_walk_in_orders =
    EXCLUDED.allows_walk_in_orders,
  requires_afa = EXCLUDED.requires_afa,
  maximum_files = EXCLUDED.maximum_files,
  maximum_file_size_bytes =
    EXCLUDED.maximum_file_size_bytes,
  allowed_extensions = EXCLUDED.allowed_extensions,
  allowed_mime_types = EXCLUDED.allowed_mime_types,
  queue_lane = EXCLUDED.queue_lane,
  estimate_mode = EXCLUDED.estimate_mode;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  branch_locked_at,
  configuration_locked_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000400201',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400101',
    'bw_print',
    'registered',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000400202',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400102',
    'bw_print',
    'registered',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000400203',
    '00000000-0000-0000-0000-000000400002',
    '00000000-0000-0000-0000-000000400101',
    'bw_print',
    'registered',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000400204',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400101',
    'bw_print',
    'registered',
    NULL,
    now()
  ),
  (
    '00000000-0000-0000-0000-000000400205',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400101',
    'photo_print',
    'registered',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000400206',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400101',
    'book_binding',
    'registered',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000400207',
    '00000000-0000-0000-0000-000000400001',
    '00000000-0000-0000-0000-000000400101',
    'bw_print',
    'registered',
    now(),
    NULL
  );

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000400101","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '',
  true
);

SET LOCAL ROLE authenticated;

-- ============================================================
-- PATH AND AUTHORIZATION BEHAVIOR
-- ============================================================

SELECT is(
  public.can_stage_registered_customer_storage_object(NULL),
  false,
  'NULL object path fails closed'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/too-short'
  ),
  false,
  'an incorrectly segmented object path fails closed'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'guest/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/1'
  ),
  false,
  'a non-Registered Storage prefix fails closed'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400102/00000000-0000-0000-0000-000000400201/1'
  ),
  false,
  'a customer cannot claim another customer path prefix'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/not-a-uuid/1'
  ),
  false,
  'a malformed submission identifier fails closed'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/0'
  ),
  false,
  'file sequence zero is rejected'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/01'
  ),
  false,
  'a noncanonical leading-zero file sequence is rejected'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/11'
  ),
  false,
  'a file sequence above the service maximum is rejected'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/1'
  ),
  true,
  'the first canonical slot for an owned eligible draft is admitted'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400201/10'
  ),
  true,
  'the configured maximum file slot for the eligible service is admitted'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400202/1'
  ),
  false,
  'another customer submission cannot be used through the caller path'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400203/1'
  ),
  false,
  'a submission attached to an inactive branch cannot stage a file'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400204/1'
  ),
  false,
  'a configuration-locked submission cannot stage another file'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400205/1'
  ),
  false,
  'an inactive service cannot stage a new file'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400206/1'
  ),
  false,
  'a service not eligible for Registered ordering cannot stage a new file'
);

SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000400101/00000000-0000-0000-0000-000000400207/2'
  ),
  true,
  'a branch-locked mutable submission can still stage later file slots'
);

RESET ROLE;

-- ============================================================
-- MIGRATION 37 BROWSER LOCKDOWN REGRESSION
-- ============================================================

CREATE TEMP TABLE expected_application_tables_040 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_application_tables_040 (table_name)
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
    FROM expected_application_tables_040 AS expected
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
    JOIN expected_application_tables_040 AS expected
      ON expected.table_name = privilege_record.table_name
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.grantee IN (
        'PUBLIC',
        'anon',
        'authenticated'
      )
  ),
  0::bigint,
  'browser-facing roles retain zero application-table column privileges'
);

SELECT * FROM finish();

ROLLBACK;
