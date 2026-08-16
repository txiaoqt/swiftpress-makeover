BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- REQUIRED OBJECT
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.get_registered_customer_upload_context(uuid)'
  ) IS NOT NULL,
  'protected Registered-Customer upload-context function exists'
);

-- ============================================================
-- FUNCTION CONTRACT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_upload_context(uuid)'::regprocedure
      AND function_record.prorettype =
        'jsonb'::regtype
      AND function_record.provolatile = 's'
      AND function_record.prosecdef = true
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_function_owner'
      AND function_record.proconfig @>
        ARRAY['search_path=pg_catalog']::text[]
  ),
  'upload-context function has the approved JSONB, STABLE, SECURITY DEFINER, owner, and search-path contract'
);

SELECT is(
  pg_catalog.pg_get_function_identity_arguments(
    'public.get_registered_customer_upload_context(uuid)'::regprocedure
  ),
  'p_submission_id uuid',
  'upload-context function accepts only the submission UUID'
);

-- ============================================================
-- EXECUTION ACL
-- ============================================================

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_registered_customer_upload_context(uuid)',
    'EXECUTE'
  ),
  'authenticated may execute the protected upload-context function'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_upload_context(uuid)',
    'EXECUTE'
  ),
  'anon cannot execute the protected upload-context function'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.get_registered_customer_upload_context(uuid)',
    'EXECUTE'
  ),
  'service_role has no direct upload-context execution grant'
);

-- ============================================================
-- ORDER_FILES RLS AND POLICY
-- ============================================================

SELECT ok(
  (
    SELECT relation_record.relrowsecurity
    FROM pg_catalog.pg_class AS relation_record
    WHERE relation_record.oid =
      'public.order_files'::regclass
  ),
  'order_files RLS remains enabled'
);

SELECT ok(
  (
    SELECT relation_record.relrowsecurity
    FROM pg_catalog.pg_class AS relation_record
    WHERE relation_record.oid =
      'public.order_submissions'::regclass
  ),
  'order_submissions RLS remains enabled'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'public.order_files'::regclass
      AND policy_record.polname =
        'order_files_protected_owner_select_registered_setup'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles =
        ARRAY[
          'swiftpress_function_owner'::regrole::oid
        ]::oid[]
  ),
  1::bigint,
  'protected-owner Registered setup-file SELECT policy exists with the approved command and role'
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
      ) LIKE '%storage_scope%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%registered%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%order_id IS NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%order_submissions%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%status%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%draft%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%configuration_locked_at IS NULL%'
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
      'public.order_files'::regclass
      AND policy_record.polname =
        'order_files_protected_owner_select_registered_setup'
  ),
  'setup-file SELECT policy preserves customer, Registered, pre-order, mutable-submission semantics'
);

-- ============================================================
-- LEAST-PRIVILEGE READ CAPABILITY
-- ============================================================

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'id',
    'SELECT'
  )
  AND has_column_privilege(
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
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'original_file_name',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'mime_type',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'extension',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'size_bytes',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'validation_status',
    'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'deleted_at',
    'SELECT'
  ),
  'protected owner has every upload-context order_files SELECT dependency'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.order_files',
    'SELECT'
  ),
  'protected owner has no table-level order_files SELECT grant'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated',
    'public.order_files',
    'SELECT'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM information_schema.column_privileges AS privilege_record
    WHERE privilege_record.grantee =
        'authenticated'
      AND privilege_record.table_schema =
        'public'
      AND privilege_record.table_name =
        'order_files'
      AND privilege_record.privilege_type =
        'SELECT'
  ),
  'authenticated retains zero direct order_files SELECT capability'
);

-- ============================================================
-- PROTECTED OWNER SAFETY
-- ============================================================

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
  'protected owner retains all seven restricted role attributes'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid =
        membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid =
        membership_record.member
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'protected owner retains no unsafe persistent role membership'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'protected owner retains no CREATE privilege on public'
);

-- ============================================================
-- FIXTURES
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
VALUES
  (
    'bw_print',
    'Upload Context B&W 042',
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
  ),
  (
    'photo_print',
    'Inactive Upload Context Photo 042',
    false,
    true,
    true,
    false,
    10,
    4096,
    ARRAY['jpg', 'jpeg', 'png'],
    ARRAY[
      'image/jpeg',
      'image/png'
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
    '00000000-0000-0000-0000-000000420001',
    'Upload Context Active Branch 042',
    'Upload Context Active Address 042',
    true
  ),
  (
    '00000000-0000-0000-0000-000000420002',
    'Upload Context Inactive Branch 042',
    'Upload Context Inactive Address 042',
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
    '00000000-0000-0000-0000-000000420101',
    'authenticated',
    'authenticated',
    'upload-context-customer-a-042@example.invalid',
    '',
    pg_catalog.now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    pg_catalog.now(),
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000420102',
    'authenticated',
    'authenticated',
    'upload-context-customer-b-042@example.invalid',
    '',
    pg_catalog.now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    pg_catalog.now(),
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000420103',
    'authenticated',
    'authenticated',
    'upload-context-admin-042@example.invalid',
    '',
    pg_catalog.now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{}'::jsonb,
    pg_catalog.now(),
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000420104',
    'authenticated',
    'authenticated',
    'upload-context-inactive-042@example.invalid',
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
  branch_id,
  is_active
)
VALUES
  (
    '00000000-0000-0000-0000-000000420101',
    'Upload Context Customer A 042',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000420102',
    'Upload Context Customer B 042',
    'customer',
    NULL,
    true
  ),
  (
    '00000000-0000-0000-0000-000000420103',
    'Upload Context Branch Admin 042',
    'branch_admin',
    '00000000-0000-0000-0000-000000420001',
    true
  ),
  (
    '00000000-0000-0000-0000-000000420104',
    'Upload Context Inactive Customer 042',
    'customer',
    NULL,
    false
  )
ON CONFLICT (id)
DO UPDATE SET
  full_name =
    EXCLUDED.full_name,
  role =
    EXCLUDED.role,
  branch_id =
    EXCLUDED.branch_id,
  is_active =
    EXCLUDED.is_active;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type
)
VALUES
  (
    '00000000-0000-0000-0000-000000420201',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420101',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420202',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420101',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420203',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420102',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420204',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420101',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420205',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420101',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420206',
    '00000000-0000-0000-0000-000000420002',
    '00000000-0000-0000-0000-000000420101',
    'bw_print',
    'registered'
  ),
  (
    '00000000-0000-0000-0000-000000420207',
    '00000000-0000-0000-0000-000000420001',
    '00000000-0000-0000-0000-000000420101',
    'photo_print',
    'registered'
  );

UPDATE public.order_submissions
SET configuration_locked_at =
  pg_catalog.now()
WHERE id =
  '00000000-0000-0000-0000-000000420204';

UPDATE public.order_submissions
SET status =
  'converted'::public.submission_status
WHERE id =
  '00000000-0000-0000-0000-000000420205';

-- ============================================================
-- CUSTOMER A REQUEST CONTEXT
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000420101","role":"authenticated"}',
  true
);

SELECT pg_catalog.set_config(
  'request.jwt.claim.sub',
  '',
  true
);

-- ============================================================
-- EMPTY UPLOAD CONTEXT
-- ============================================================

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.empty_context_042',
  public.get_registered_customer_upload_context(
    '00000000-0000-0000-0000-000000420201'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'submission_id'
  ),
  '00000000-0000-0000-0000-000000420201',
  'own upload context returns the requested submission identifier'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'branch_id'
  ),
  '00000000-0000-0000-0000-000000420001',
  'own upload context returns the persisted submission branch'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'service_code'
  ),
  'bw_print',
  'own upload context returns the persisted service code'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'branch_locked'
  )::boolean,
  false,
  'empty setup reports the branch as unlocked'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'maximum_files'
  )::integer,
  2,
  'upload context returns the current service maximum file count'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'maximum_file_size_bytes'
  )::bigint,
  4096::bigint,
  'upload context returns the current service maximum file size'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb -> 'allowed_extensions'
  ),
  '["pdf","docx"]'::jsonb,
  'upload context returns the current allowed extensions'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb -> 'allowed_mime_types'
  ),
  '["application/pdf","application/vnd.openxmlformats-officedocument.wordprocessingml.document"]'::jsonb,
  'upload context returns the current allowed MIME types'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'file_count'
  )::integer,
  0,
  'empty upload context reports zero active files'
);

SELECT is(
  jsonb_array_length(
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb -> 'files'
  ),
  0,
  'empty upload context returns an empty file list'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'next_file_sequence'
  )::integer,
  1,
  'empty upload context proposes file slot one'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'next_storage_object_name'
  ),
  'registered/00000000-0000-0000-0000-000000420101/00000000-0000-0000-0000-000000420201/1',
  'empty upload context returns the canonical next Storage object name'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.empty_context_042'
    )::jsonb ->> 'can_upload_more'
  )::boolean,
  true,
  'empty upload context allows another file'
);

-- ============================================================
-- PHYSICAL SLOT TWO FIRST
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
  '00000000-0000-0000-0000-000000420202',
  2,
  'registered',
  'second-slot-first-042.pdf',
  'application/pdf',
  'pdf',
  2048,
  'order-files',
  'test/042/second-slot-first'
);

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.gap_context_042',
  public.get_registered_customer_upload_context(
    '00000000-0000-0000-0000-000000420202'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.gap_context_042'
    )::jsonb ->> 'branch_locked'
  )::boolean,
  true,
  'first active registered file is reflected as a locked branch'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.gap_context_042'
    )::jsonb ->> 'file_count'
  )::integer,
  1,
  'one active registered file is reported'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.gap_context_042'
    )::jsonb ->> 'next_file_sequence'
  )::integer,
  1,
  'upload context selects the lowest unused physical slot instead of max plus one'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.gap_context_042'
    )::jsonb ->> 'next_storage_object_name'
  ),
  'registered/00000000-0000-0000-0000-000000420101/00000000-0000-0000-0000-000000420202/1',
  'gap context generates the canonical Storage path for the lowest unused slot'
);

-- ============================================================
-- FILL THE REMAINING SLOT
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
  '00000000-0000-0000-0000-000000420202',
  1,
  'registered',
  'first-slot-second-042.pdf',
  'application/pdf',
  'pdf',
  1024,
  'order-files',
  'test/042/first-slot-second'
);

SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress_test.full_context_042',
  public.get_registered_customer_upload_context(
    '00000000-0000-0000-0000-000000420202'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ->> 'file_count'
  )::integer,
  2,
  'full upload context reports both active files'
);

SELECT is(
  jsonb_array_length(
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files'
  ),
  2,
  'full upload context returns two file metadata objects'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ->> 'file_sequence'
  )::integer,
  1,
  'customer file metadata is ordered by file sequence ascending'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 1 ->> 'file_sequence'
  )::integer,
  2,
  'customer file metadata preserves the second sequence position'
);

SELECT is(
  (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ->> 'can_upload_more'
  )::boolean,
  false,
  'no further upload is proposed when every physical service slot is occupied'
);

SELECT ok(
  (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'next_file_sequence'
  ) = 'null'::jsonb
  AND (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'next_storage_object_name'
  ) = 'null'::jsonb,
  'full upload context returns null next-slot and Storage-path values'
);

-- ============================================================
-- CUSTOMER-VISIBLE DATA MINIMIZATION
-- ============================================================

SELECT ok(
  NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'customer_id'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'guest_session_id'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'order_id'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'subtotal_amount'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'total_amount'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb ? 'calculation_snapshot'
  ),
  'upload context does not expose ownership, order, pricing, or calculation fields'
);

SELECT ok(
  NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'original_bucket'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'original_object_path'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'preview_bucket'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'preview_object_path'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'sha256_hex'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'retention_delete_at'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'deleted_at'
  )
  AND NOT (
    pg_catalog.current_setting(
      'swiftpress_test.full_context_042'
    )::jsonb -> 'files' -> 0 ? 'deletion_reason'
  ),
  'customer file metadata does not expose private Storage, hash, retention, or deletion internals'
);

-- ============================================================
-- OWNERSHIP / LIFECYCLE REJECTION
-- ============================================================

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420203'
    )
  $$,
  'P0002',
  'SwiftPress Registered-Customer submission does not exist',
  'another customer submission is indistinguishable from a missing submission'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000429999'
    )
  $$,
  'P0002',
  'SwiftPress Registered-Customer submission does not exist',
  'missing submission is rejected without ownership information disclosure'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      NULL
    )
  $$,
  '22004',
  'SwiftPress submission identifier must not be NULL',
  'NULL submission identifier is rejected'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420204'
    )
  $$,
  '55000',
  'SwiftPress submission configuration is already locked',
  'configuration-locked submission cannot expose mutable upload context'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420205'
    )
  $$,
  '55000',
  'SwiftPress submission no longer accepts upload-context reads',
  'non-draft submission cannot expose mutable upload context'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420206'
    )
  $$,
  '55000',
  'SwiftPress submission branch is inactive',
  'inactive persisted branch prevents upload-context continuation'
);

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420207'
    )
  $$,
  '55000',
  'SwiftPress submission service is inactive or does not allow Registered-Customer ordering',
  'inactive service prevents unlocked setup upload continuation'
);

RESET ROLE;

-- ============================================================
-- BRANCH ADMIN REJECTION
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000420103","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420201'
    )
  $$,
  '42501',
  'SwiftPress upload-context read requires an active Registered Customer profile',
  'Branch Admin cannot execute the Registered-Customer upload-context workflow'
);

RESET ROLE;

-- ============================================================
-- INACTIVE CUSTOMER REJECTION
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000420104","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$
    SELECT public.get_registered_customer_upload_context(
      '00000000-0000-0000-0000-000000420201'
    )
  $$,
  '42501',
  'SwiftPress upload-context read requires an active Registered Customer profile',
  'inactive customer cannot execute the upload-context workflow'
);

RESET ROLE;

SELECT * FROM finish();

ROLLBACK;
