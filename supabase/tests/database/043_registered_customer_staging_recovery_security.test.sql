BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SELECT plan(43);

-- ============================================================
-- EXISTING STAGING HELPER CONTRACT
-- ============================================================

-- 1
SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  1::bigint,
  'the Registered-Customer staging helper still exists exactly once'
);

-- 2
SELECT ok(
  (
    SELECT
      function_record.prorettype =
        'boolean'::regtype
      AND function_record.pronargs = 1
      AND function_record.provolatile = 's'
      AND function_record.prosecdef
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND 'search_path=pg_catalog' =
        ANY(
          COALESCE(
            function_record.proconfig,
            ARRAY[]::text[]
          )
        )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'the staging helper preserves its boolean STABLE SECURITY DEFINER protected-owner contract'
);

-- 3
SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.can_stage_registered_customer_storage_object(text)',
    'EXECUTE'
  )
  AND (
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
      'public.can_stage_registered_customer_storage_object(text)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type =
        'EXECUTE'
  ) = 0,
  'the staging helper preserves exact browser execution admission and PUBLIC/anon/service-role denial'
);

-- 4
SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%FROM public.order_files AS file_record%'
      AND pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%file_record.submission_id =%v_submission_id%'
      AND pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%file_record.file_sequence =%v_file_sequence%'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_stage_registered_customer_storage_object(text)'
    )
  ),
  'the staging helper contains the physical order_files slot-occupancy guard'
);

-- ============================================================
-- RECOVERY HELPER CONTRACT
-- ============================================================

-- 5
SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc
    WHERE oid = to_regprocedure(
      'public.can_manage_registered_customer_unregistered_storage_object(text)'
    )
  ),
  1::bigint,
  'the unregistered staging recovery helper exists exactly once'
);

-- 6
SELECT ok(
  (
    SELECT
      function_record.prorettype =
        'boolean'::regtype
      AND function_record.pronargs = 1
      AND pg_catalog.pg_get_function_identity_arguments(
        function_record.oid
      ) =
        'p_object_name text'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_manage_registered_customer_unregistered_storage_object(text)'
    )
  ),
  'the recovery helper accepts exactly one text argument and returns boolean'
);

-- 7
SELECT ok(
  (
    SELECT
      function_record.provolatile = 's'
      AND function_record.prosecdef
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND 'search_path=pg_catalog' =
        ANY(
          COALESCE(
            function_record.proconfig,
            ARRAY[]::text[]
          )
        )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_manage_registered_customer_unregistered_storage_object(text)'
    )
  ),
  'the recovery helper is STABLE SECURITY DEFINER with the protected owner and safe search path'
);

-- 8
SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.can_manage_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.can_manage_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.can_manage_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND (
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
      'public.can_manage_registered_customer_unregistered_storage_object(text)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type =
        'EXECUTE'
  ) = 0,
  'the recovery helper is executable only through the authenticated application boundary'
);

-- ============================================================
-- STORAGE POLICY CONTRACT
-- ============================================================

-- 9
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
  'the established authenticated Storage INSERT policy remains present'
);

-- 10
SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_select_unregistered_stage'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'authenticated'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the authenticated unregistered-stage SELECT policy exists'
);

-- 11
SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%bucket_id%order-files%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%owner_id%current_profile_id()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE
        '%can_manage_registered_customer_unregistered_storage_object(name)%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_select_unregistered_stage'
  ),
  'the SELECT policy binds the private bucket, current object owner, and recovery helper'
);

-- 12
SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_delete_unregistered_stage'
      AND policy_record.polcmd = 'd'
      AND policy_record.polroles = ARRAY[
        'authenticated'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the authenticated unregistered-stage DELETE policy exists'
);

-- 13
SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%bucket_id%order-files%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%owner_id%current_profile_id()%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE
        '%can_delete_registered_customer_unregistered_storage_object(name)%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_delete_unregistered_stage'
  ),
  'the DELETE policy binds the private bucket, current object owner, and delete-specific serialization helper'
);

-- 14
SELECT ok(
  (
    SELECT relrowsecurity
    FROM pg_catalog.pg_class
    WHERE oid =
      'storage.objects'::regclass
  ),
  'storage.objects remains protected by Row Level Security'
);

-- ============================================================
-- LEAST-PRIVILEGE DEPENDENCIES
-- ============================================================

-- 15
SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'submission_id',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'file_sequence',
    'SELECT'
  ),
  'the protected owner has the existing narrow physical-slot read dependencies'
);

-- 16
SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'SELECT'
  ),
  'the protected owner still has no table-level order_files SELECT grant'
);

-- 17
CREATE TEMP TABLE expected_application_tables_043 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_application_tables_043 (
  table_name
)
VALUES
  ('branches'),
  ('profiles'),
  ('shop_settings'),
  ('services'),
  ('coverage_tiers'),
  ('photo_print_options'),
  ('finishing_options'),
  ('inventory_items'),
  ('document_print_rates'),
  ('book_binding_rates'),
  ('photo_print_rates'),
  ('finishing_rates'),
  ('tarpaulin_settings'),
  ('tarpaulin_sizes'),
  ('tarpaulin_materials'),
  ('tarpaulin_rates'),
  ('tarpaulin_addon_options'),
  ('tarpaulin_addon_rates'),
  ('etc_baselines'),
  ('guest_sessions'),
  ('order_submissions'),
  ('orders'),
  ('order_files'),
  ('submission_finishing_items'),
  ('submission_tarpaulin_details'),
  ('submission_tarpaulin_addons'),
  ('file_analyses'),
  ('file_page_analyses'),
  ('submission_cost_items'),
  ('payments'),
  ('queue_entries'),
  ('order_estimates'),
  ('order_status_history'),
  ('claim_tokens'),
  ('release_records'),
  ('notifications'),
  ('push_subscriptions'),
  ('branch_inventory'),
  ('inventory_usage_rules'),
  ('inventory_transactions');

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables_043 AS expected
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.nspname =
        'public'
    JOIN pg_catalog.pg_class AS table_record
      ON table_record.relnamespace =
        namespace_record.oid
     AND table_record.relname =
        expected.table_name
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        table_record.relacl,
        pg_catalog.acldefault(
          'r',
          table_record.relowner
        )
      )
    ) AS acl_record
    LEFT JOIN pg_catalog.pg_roles AS grantee_record
      ON grantee_record.oid =
        acl_record.grantee
    WHERE acl_record.grantee = 0
       OR grantee_record.rolname IN (
         'anon',
         'authenticated'
       )
  ),
  0::bigint,
  'Migration 37 browser application-table lockdown remains intact across all 40 application tables'
);

-- 18
SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_roles
    WHERE rolname =
        'swiftpress_function_owner'
      AND rolcanlogin = false
      AND rolinherit = false
      AND rolsuper = false
      AND rolcreatedb = false
      AND rolcreaterole = false
      AND rolreplication = false
      AND rolbypassrls = false
  ),
  1::bigint,
  'the protected function owner retains all seven restricted role attributes'
);

-- ============================================================
-- ROLLBACK-SAFE BEHAVIOR FIXTURES
-- ============================================================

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
VALUES (
  'bw_print',
  'Staging Recovery B&W 043',
  true,
  true,
  true,
  true,
  2,
  4096,
  ARRAY[
    'pdf',
    'docx'
  ],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ],
  'standard',
  'queue_based'
)
ON CONFLICT (code)
DO UPDATE SET
  display_name =
    EXCLUDED.display_name,
  is_active =
    EXCLUDED.is_active,
  allows_registered_orders =
    EXCLUDED.allows_registered_orders,
  allows_walk_in_orders =
    EXCLUDED.allows_walk_in_orders,
  requires_afa =
    EXCLUDED.requires_afa,
  maximum_files =
    EXCLUDED.maximum_files,
  maximum_file_size_bytes =
    EXCLUDED.maximum_file_size_bytes,
  allowed_extensions =
    EXCLUDED.allowed_extensions,
  allowed_mime_types =
    EXCLUDED.allowed_mime_types,
  queue_lane =
    EXCLUDED.queue_lane,
  estimate_mode =
    EXCLUDED.estimate_mode;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000430001',
    'Staging Recovery Active Branch 043',
    'Staging Recovery Active Address 043',
    true
  ),
  (
    '00000000-0000-0000-0000-000000430002',
    'Staging Recovery Inactive Branch 043',
    'Staging Recovery Inactive Address 043',
    false
  )
ON CONFLICT (id)
DO UPDATE SET
  name =
    EXCLUDED.name,
  address =
    EXCLUDED.address,
  is_active =
    EXCLUDED.is_active;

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
    '00000000-0000-0000-0000-000000430101',
    'authenticated',
    'authenticated',
    'staging-recovery-a-043@example.invalid',
    '',
    pg_catalog.now(),
    '{"provider":"email"}'::jsonb,
    '{}'::jsonb,
    pg_catalog.now(),
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000430102',
    'authenticated',
    'authenticated',
    'staging-recovery-b-043@example.invalid',
    '',
    pg_catalog.now(),
    '{"provider":"email"}'::jsonb,
    '{}'::jsonb,
    pg_catalog.now(),
    pg_catalog.now()
  )
ON CONFLICT (id)
DO NOTHING;

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000430101',
    'Staging Recovery Customer A 043',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000430102',
    'Staging Recovery Customer B 043',
    'customer',
    NULL,
    true
  )
ON CONFLICT (id)
DO UPDATE SET
  full_name =
    EXCLUDED.full_name,
  role =
    'customer',
  branch_id =
    NULL,
  is_active =
    true;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  branch_locked_at,
  configuration_locked_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000430201',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430202',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430203',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430204',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430102',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430205',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    pg_catalog.now(),
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000430206',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'processing',
    pg_catalog.now(),
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430207',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    pg_catalog.now(),
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430208',
    '00000000-0000-0000-0000-000000430002',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  ),
  (
    '00000000-0000-0000-0000-000000430209',
    '00000000-0000-0000-0000-000000430001',
    '00000000-0000-0000-0000-000000430101',
    'bw_print',
    'registered',
    'draft',
    NULL,
    NULL
  );

-- Occupied active physical slot.
INSERT INTO public.order_files (
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path
)
VALUES (
  '00000000-0000-0000-0000-000000430202',
  1,
  'registered',
  'occupied-active-043.pdf',
  'application/pdf',
  'pdf',
  1024,
  'order-files',
  'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430202/1'
);

-- Occupied deleted metadata slot.
INSERT INTO public.order_files (
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path,
  deleted_at,
  deletion_reason
)
VALUES (
  '00000000-0000-0000-0000-000000430203',
  1,
  'registered',
  'occupied-deleted-043.pdf',
  'application/pdf',
  'pdf',
  1024,
  'order-files',
  'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430203/1',
  pg_catalog.now(),
  'Test 043 deleted physical-slot fixture'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000430101","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '',
  true
);

SET LOCAL ROLE authenticated;

-- ============================================================
-- STAGING OCCUPANCY BEHAVIOR
-- ============================================================

-- 19
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430201/1'
  ),
  true,
  'an own mutable unoccupied physical slot remains eligible for staging'
);

-- 20
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430202/1'
  ),
  false,
  'an active order_files physical slot cannot be staged again'
);

-- 21
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430203/1'
  ),
  false,
  'a deleted order_files metadata slot remains physically occupied and cannot be staged again'
);

-- 22
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430204/1'
  ),
  false,
  'another customer submission remains invisible even when the path uses the caller customer prefix'
);

-- 23
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430207/2'
  ),
  true,
  'a branch-locked mutable submission can still stage a later unoccupied file slot'
);

-- ============================================================
-- UNREGISTERED STAGE RECOVERY BEHAVIOR
-- ============================================================

-- 24
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430201/1'
  ),
  true,
  'an own mutable unregistered staging path is recoverable'
);

-- 25
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430202/1'
  ),
  false,
  'a registered active physical slot is not recoverable as unregistered staging'
);

-- 26
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430203/1'
  ),
  false,
  'a deleted metadata physical slot is not recoverable as unregistered staging'
);

-- 27
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430204/1'
  ),
  false,
  'another customer submission cannot be managed through the recovery helper'
);

-- 28
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/not-a-uuid/1'
  ),
  false,
  'a malformed recovery path fails closed'
);

-- 29
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430102/00000000-0000-0000-0000-000000430201/1'
  ),
  false,
  'a recovery path with another customer prefix fails closed'
);

-- 30
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430205/1'
  ),
  false,
  'configuration-locked submissions cannot use customer staging recovery'
);

-- 31
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430206/1'
  ),
  false,
  'non-draft submissions cannot use customer staging recovery'
);

-- 32
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430207/2'
  ),
  true,
  'branch locking does not prevent cleanup of a later unregistered staged object'
);

-- 33
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430208/1'
  ),
  false,
  'an inactive persisted branch cannot admit new staging'
);

-- 34
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430208/1'
  ),
  true,
  'an inactive branch does not strand an otherwise recoverable unregistered staging object'
);

RESET ROLE;

UPDATE public.services
SET is_active = false
WHERE code = 'bw_print';

SET LOCAL ROLE authenticated;

-- 35
SELECT is(
  public.can_stage_registered_customer_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430209/1'
  ),
  false,
  'an inactive service cannot admit new staging'
);

-- 36
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430209/1'
  ),
  true,
  'an inactive service does not strand an otherwise recoverable unregistered staging object'
);

RESET ROLE;

UPDATE public.services
SET is_active = true
WHERE code = 'bw_print';

SET LOCAL ROLE authenticated;

-- 37
SELECT is(
  public.can_manage_registered_customer_unregistered_storage_object(
    'registered/00000000-0000-0000-0000-000000430101/00000000-0000-0000-0000-000000430201/3'
  ),
  true,
  'recovery remains available for an own unregistered positive physical slot even when the current service maximum is lower'
);

RESET ROLE;

-- ============================================================
-- DELETE SERIALIZATION CONTRACT
-- ============================================================

-- 38
SELECT ok(
  (
    SELECT
      count(*) = 1
      AND bool_and(
        function_record.prorettype =
          'boolean'::regtype
        AND function_record.pronargs = 1
        AND pg_catalog.pg_get_function_identity_arguments(
          function_record.oid
        ) = 'p_object_name text'
      )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_delete_registered_customer_unregistered_storage_object(text)'
    )
  ),
  'the delete-specific helper exists exactly once with one text argument and a boolean return type'
);

-- 39
SELECT ok(
  (
    SELECT
      function_record.provolatile = 'v'
      AND function_record.prosecdef
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND 'search_path=pg_catalog' =
        ANY(
          COALESCE(
            function_record.proconfig,
            ARRAY[]::text[]
          )
        )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_delete_registered_customer_unregistered_storage_object(text)'
    )
  ),
  'the delete-specific helper is VOLATILE SECURITY DEFINER with the protected owner and safe search path'
);

-- 40
SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.can_delete_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.can_delete_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.can_delete_registered_customer_unregistered_storage_object(text)',
    'EXECUTE'
  )
  AND (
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
      'public.can_delete_registered_customer_unregistered_storage_object(text)'
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ) = 0,
  'the delete-specific helper is executable only through the authenticated application boundary'
);

-- 41
SELECT ok(
  (
    SELECT pg_catalog.pg_get_expr(
      policy_record.polqual,
      policy_record.polrelid
    ) LIKE
      '%can_delete_registered_customer_unregistered_storage_object(name)%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_delete_unregistered_stage'
  )
  AND (
    SELECT pg_catalog.pg_get_expr(
      policy_record.polqual,
      policy_record.polrelid
    ) LIKE
      '%can_manage_registered_customer_unregistered_storage_object(name)%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_registered_customer_select_unregistered_stage'
  ),
  'Storage DELETE uses the locking helper while Storage SELECT remains on the non-locking management helper'
);

-- 42
SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%pg_advisory_xact_lock%'
      AND pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%swiftpress:order-files:%'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.register_registered_customer_staged_file(text,text)'
    )
  ),
  'active-file registration uses the shared transaction-level advisory-lock namespace'
);

-- 43
SELECT ok(
  (
    SELECT
      pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%pg_advisory_xact_lock%'
      AND pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE '%swiftpress:order-files:%'
      AND pg_catalog.pg_get_functiondef(
        function_record.oid
      ) LIKE
        '%can_manage_registered_customer_unregistered_storage_object%'
      AND (
        pg_catalog.length(
          pg_catalog.pg_get_functiondef(
            function_record.oid
          )
        )
        - pg_catalog.length(
          pg_catalog.replace(
            pg_catalog.pg_get_functiondef(
              function_record.oid
            ),
            'can_manage_registered_customer_unregistered_storage_object',
            ''
          )
        )
      ) / pg_catalog.length(
        'can_manage_registered_customer_unregistered_storage_object'
      ) >= 2
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = to_regprocedure(
      'public.can_delete_registered_customer_unregistered_storage_object(text)'
    )
  ),
  'the delete-specific helper locks the shared namespace and revalidates management authority before and after locking'
);

SELECT * FROM finish();

ROLLBACK;
