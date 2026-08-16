BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- REQUIRED OBJECTS
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.validate_service_file_limit()'
  ) IS NOT NULL,
  'validate_service_file_limit function exists'
);

SELECT ok(
  to_regprocedure(
    'public.lock_branch_on_first_file()'
  ) IS NOT NULL,
  'lock_branch_on_first_file function exists'
);

SELECT ok(
  to_regprocedure(
    'public.register_registered_customer_staged_file(text,text)'
  ) IS NOT NULL,
  'protected Registered-Customer staged-file registration function exists'
);

-- ============================================================
-- ORDER_FILES RLS
-- ============================================================

SELECT ok(
  (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid =
      'public.order_files'::regclass
  ),
  'order_files has Row Level Security enabled'
);

SELECT ok(
  (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid =
      'public.order_submissions'::regclass
  ),
  'existing order_submissions RLS remains enabled'
);

-- ============================================================
-- FUNCTION CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.validate_service_file_limit()'::regprocedure
      AND function_record.prorettype =
        'trigger'::regtype
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = false
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND function_record.proconfig @>
        ARRAY['search_path=pg_catalog']::text[]
  ),
  'validate_service_file_limit has the approved trigger-function security contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.lock_branch_on_first_file()'::regprocedure
      AND function_record.prorettype =
        'trigger'::regtype
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = false
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND function_record.proconfig @>
        ARRAY['search_path=pg_catalog']::text[]
  ),
  'lock_branch_on_first_file has the approved trigger-function security contract'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.register_registered_customer_staged_file(text,text)'::regprocedure
      AND function_record.prorettype =
        'uuid'::regtype
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = true
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND function_record.proconfig @>
        ARRAY['search_path=pg_catalog']::text[]
      AND pg_catalog.pg_get_function_identity_arguments(
        function_record.oid
      ) = 'p_object_name text, p_original_file_name text'
  ),
  'staged-file registration RPC has the approved identity, owner, volatility, SECURITY DEFINER, return type, and search path'
);

-- ============================================================
-- FUNCTION EXECUTION ACL
-- ============================================================

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.register_registered_customer_staged_file(text,text)',
    'EXECUTE'
  ),
  'authenticated may execute the protected registration RPC'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.register_registered_customer_staged_file(text,text)',
    'EXECUTE'
  ),
  'anon cannot execute the protected registration RPC'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.register_registered_customer_staged_file(text,text)',
    'EXECUTE'
  ),
  'service_role has no direct registration RPC execution grant'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.validate_service_file_limit()',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public.lock_branch_on_first_file()',
    'EXECUTE'
  ),
  'authenticated cannot directly execute the trigger functions'
);

-- ============================================================
-- REQUIRED TRIGGERS
-- AFTER INSERT FOR EACH ROW => tgtype 5
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.order_files'::regclass
      AND trigger_record.tgname =
        'validate_service_file_limit'
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgenabled = 'O'
      AND trigger_record.tgtype = 5
      AND trigger_record.tgfoid =
        'public.validate_service_file_limit()'::regprocedure
  ),
  'validate_service_file_limit is exactly an enabled AFTER INSERT FOR EACH ROW order_files trigger'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.order_files'::regclass
      AND trigger_record.tgname =
        'lock_submission_branch_after_first_file'
      AND trigger_record.tgisinternal = false
      AND trigger_record.tgenabled = 'O'
      AND trigger_record.tgtype = 5
      AND trigger_record.tgfoid =
        'public.lock_branch_on_first_file()'::regprocedure
  ),
  'lock_submission_branch_after_first_file is exactly an enabled AFTER INSERT FOR EACH ROW order_files trigger'
);

-- ============================================================
-- REQUIRED POLICIES
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'order_files'
      AND policyname =
        'order_files_protected_owner_insert_registered_pending'
      AND cmd = 'INSERT'
  ),
  'protected-owner Registered pending order_files INSERT policy exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'order_submissions'
      AND policyname =
        'order_submissions_protected_owner_update_first_file_branch_lock'
      AND cmd = 'UPDATE'
  ),
  'protected-owner first-file branch-lock UPDATE policy exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname =
        'storage_objects_protected_owner_select_staged_order_file'
      AND cmd = 'SELECT'
  ),
  'protected-owner staged Storage-object SELECT policy exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname =
        'storage_objects_registered_customer_stage_order_file'
      AND cmd = 'INSERT'
  ),
  'Migration 43 authenticated Storage staging policy remains present'
);

-- ============================================================
-- LEAST-PRIVILEGE ACCESS
-- ============================================================

SELECT ok(
  has_schema_privilege(
    'swiftpress_function_owner',
    'storage',
    'USAGE'
  ),
  'protected owner has Storage schema USAGE'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'storage.objects',
    'bucket_id',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'storage.objects',
    'name',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'storage.objects',
    'owner_id',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'storage.objects',
    'metadata',
    'SELECT'
  ),
  'protected owner has only the required Storage-object metadata reads'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'id',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'submission_id',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'file_sequence',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'storage_scope',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'original_file_name',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'mime_type',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'extension',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'size_bytes',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'original_bucket',
    'INSERT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'original_object_path',
    'INSERT'
  ),
  'protected owner has the required narrow order_files INSERT columns'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'INSERT'
  ),
  'protected owner has no table-level order_files INSERT grant'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_locked_at',
    'UPDATE'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'status',
    'UPDATE'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'configuration_locked_at',
    'UPDATE'
  ),
  'protected owner may update branch_locked_at but not submission status or configuration lock'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated',
    'public.order_files',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.order_files',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.order_files',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.order_files',
    'DELETE'
  ),
  'authenticated retains zero direct order_files table privileges'
);

-- ============================================================
-- BEHAVIOR FIXTURES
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
  'B&W Print',
  true,
  true,
  true,
  true,
  2,
  4096,
  ARRAY['pdf', 'docx'],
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
VALUES (
  '00000000-0000-0000-0000-000000410001',
  'Active File Registration Branch 041',
  'Active File Registration Address 041',
  true
)
ON CONFLICT (id)
DO UPDATE SET
  name = EXCLUDED.name,
  address = EXCLUDED.address,
  is_active = true;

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
VALUES (
  '00000000-0000-0000-0000-000000410002',
  'authenticated',
  'authenticated',
  'swiftpress-active-file-041@example.invalid',
  '',
  pg_catalog.now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  pg_catalog.now(),
  pg_catalog.now()
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (
  id,
  full_name,
  role,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000410002',
  'Active File Registration Customer 041',
  'customer',
  true
)
ON CONFLICT (id)
DO UPDATE SET
  full_name = EXCLUDED.full_name,
  role = 'customer',
  branch_id = NULL,
  is_active = true;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type
)
VALUES
  (
    '00000000-0000-0000-0000-000000410101',
    '00000000-0000-0000-0000-000000410001',
    '00000000-0000-0000-0000-000000410002',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000410102',
    '00000000-0000-0000-0000-000000410001',
    '00000000-0000-0000-0000-000000410002',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000410103',
    '00000000-0000-0000-0000-000000410001',
    '00000000-0000-0000-0000-000000410002',
    'bw_print',
    'registered'
  );

-- ============================================================
-- FIRST ACTIVE FILE LOCKS BRANCH
-- ============================================================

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
  '00000000-0000-0000-0000-000000410101',
  1,
  'registered',
  'first-file-041.pdf',
  'application/pdf',
  'pdf',
  1024,
  'order-files',
  'test/041/first-file'
);

SELECT ok(
  (
    SELECT branch_locked_at IS NOT NULL
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000410101'
  ),
  'first active order_file insertion locks the submission branch'
);

SELECT ok(
  (
    SELECT configuration_locked_at IS NULL
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000410101'
  ),
  'first-file branch locking does not lock submission configuration'
);

CREATE TEMP TABLE first_lock_snapshot_041
ON COMMIT DROP
AS
SELECT branch_locked_at
FROM public.order_submissions
WHERE id =
  '00000000-0000-0000-0000-000000410101';

-- ============================================================
-- LATER FILE RETAINS ORIGINAL LOCK TIMESTAMP
-- ============================================================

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
  '00000000-0000-0000-0000-000000410101',
  2,
  'registered',
  'second-file-041.pdf',
  'application/pdf',
  'pdf',
  2048,
  'order-files',
  'test/041/second-file'
);

SELECT ok(
  (
    SELECT current_submission.branch_locked_at
      IS NOT DISTINCT FROM
      original_lock.branch_locked_at
    FROM public.order_submissions
      AS current_submission
    CROSS JOIN first_lock_snapshot_041
      AS original_lock
    WHERE current_submission.id =
      '00000000-0000-0000-0000-000000410101'
  ),
  'later file insertion preserves the original first-file branch-lock timestamp'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000410101'
  ),
  2::bigint,
  'service permits exactly the two configured valid file slots'
);

-- ============================================================
-- FILE-SLOT LIMIT
-- ============================================================

SELECT throws_ok(
  $$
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
      '00000000-0000-0000-0000-000000410102',
      3,
      'registered',
      'over-slot-limit-041.pdf',
      'application/pdf',
      'pdf',
      1024,
      'order-files',
      'test/041/over-slot-limit'
    )
  $$,
  '23514',
  NULL::text,
  'file sequence above service maximum is rejected'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000410102'
  ),
  0::bigint,
  'rejected over-limit file row is rolled back'
);

SELECT ok(
  (
    SELECT branch_locked_at IS NULL
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000410102'
  ),
  'failed over-limit first file does not leave a branch lock behind'
);

-- ============================================================
-- PER-FILE SIZE LIMIT
-- ============================================================

SELECT throws_ok(
  $$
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
      '00000000-0000-0000-0000-000000410103',
      1,
      'registered',
      'oversize-041.pdf',
      'application/pdf',
      'pdf',
      4097,
      'order-files',
      'test/041/oversize'
    )
  $$,
  '23514',
  NULL::text,
  'file larger than service maximum is rejected'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000410103'
  ),
  0::bigint,
  'rejected oversized file row is rolled back'
);

SELECT ok(
  (
    SELECT branch_locked_at IS NULL
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000410103'
  ),
  'failed oversized first file does not leave a branch lock behind'
);

-- ============================================================
-- EXISTING BRANCH-CHANGE RPC INTEGRATION
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000410002","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$
    SELECT public.change_registered_customer_submission_branch(
      '00000000-0000-0000-0000-000000410101',
      '00000000-0000-0000-0000-000000410001'
    )
  $$,
  '55000',
  'SwiftPress submission branch is already locked',
  'existing pre-upload branch reassignment rejects a submission after first-file locking'
);

SELECT throws_ok(
  $$
    SELECT public.register_registered_customer_staged_file(
      'registered/00000000-0000-0000-0000-000000410002/00000000-0000-0000-0000-000000410102/1',
      'missing-object-041.pdf'
    )
  $$,
  'P0002',
  'SwiftPress staged Storage object does not exist or is not accessible',
  'registration fails closed when an admissible path has no accessible staged Storage object'
);

RESET ROLE;

SELECT ok(
  (
    SELECT branch_locked_at IS NULL
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000410102'
  ),
  'missing staged object does not establish a branch lock'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.order_files
    WHERE submission_id =
      '00000000-0000-0000-0000-000000410102'
  ),
  0::bigint,
  'missing staged object creates no order_files row'
);

-- ============================================================
-- PROTECTED OWNER SECURITY FOUNDATION PRESERVED
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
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
  'protected function owner retains all required restricted role attributes'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'protected function owner retains no persistent CREATE on public schema'
);

SELECT * FROM finish();

ROLLBACK;
