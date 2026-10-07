BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION STRUCTURE AND ACLS
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.get_registered_customer_file_validation_context(uuid)'
  ) IS NOT NULL,
  'trusted Registered-Customer validation-context function exists'
);

SELECT ok(
  to_regprocedure(
    'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)'
  ) IS NOT NULL,
  'trusted Registered-Customer validation-completion function exists'
);

SELECT ok(
  (
    SELECT
      function_record.prorettype = 'jsonb'::regtype
      AND function_record.provolatile = 's'
      AND function_record.prosecdef = true
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_file_validation_owner'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(
          function_record.proconfig,
          ARRAY[]::text[]
        )
      )
      AND pg_catalog.pg_get_function_identity_arguments(
        function_record.oid
      ) = 'p_file_id uuid'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_validation_context(uuid)'::regprocedure
  ),
  'validation-context function has the approved JSONB STABLE SECURITY DEFINER validation-owner and safe search path contract'
);

SELECT ok(
  (
    SELECT
      function_record.prorettype = 'uuid'::regtype
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = true
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_file_validation_owner'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(
          function_record.proconfig,
          ARRAY[]::text[]
        )
      )
      AND pg_catalog.pg_get_function_identity_arguments(
        function_record.oid
      ) =
        'p_file_id uuid, p_expected_original_object_path text, p_validation_status file_validation_status, p_sha256_hex text, p_page_count integer, p_validation_message text, p_preview_bucket text, p_preview_object_path text, p_preview_generated_at timestamp with time zone'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)'::regprocedure
  ),
  'validation-completion function has the approved UUID VOLATILE SECURITY DEFINER validation-owner signature and safe search path contract'
);

SELECT ok(
  has_function_privilege(
    'service_role',
    'public.get_registered_customer_file_validation_context(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public.get_registered_customer_file_validation_context(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_file_validation_context(uuid)',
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
    WHERE function_record.oid =
      'public.get_registered_customer_file_validation_context(uuid)'::regprocedure
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ) = 0,
  'validation-context execution is granted to service_role and denied to browser roles and PUBLIC'
);

SELECT ok(
  has_function_privilege(
    'service_role',
    'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)',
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
    WHERE function_record.oid =
      'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)'::regprocedure
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ) = 0,
  'validation-completion execution is granted to service_role and denied to browser roles and PUBLIC'
);

-- ============================================================
-- DEDICATED VALIDATION OWNER AND BROWSER LOCKDOWN
-- ============================================================

SELECT ok(
  (
    SELECT count(*) = 1
    FROM pg_catalog.pg_roles AS role_record
    WHERE role_record.rolname =
      'swiftpress_file_validation_owner'
      AND NOT role_record.rolcanlogin
      AND NOT role_record.rolinherit
      AND NOT role_record.rolsuper
      AND NOT role_record.rolcreatedb
      AND NOT role_record.rolcreaterole
      AND NOT role_record.rolreplication
      AND NOT role_record.rolbypassrls
  )
  AND NOT has_schema_privilege(
    'swiftpress_file_validation_owner', 'public', 'CREATE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE membership_record.roleid =
        'swiftpress_file_validation_owner'::regrole
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  'dedicated validation owner exists exactly once with every restrictive attribute and no persistent CREATE or unsafe membership'
);

SELECT ok(
  NOT has_column_privilege(
    'service_role', 'public.order_files', 'id', 'SELECT'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'validation_status', 'SELECT'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_submissions', 'service_code', 'SELECT'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.services', 'allowed_mime_types', 'SELECT'
  )
  AND NOT has_table_privilege(
    'service_role', 'public.order_files', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'sha256_hex', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'page_count', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'validation_status', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'validation_message', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'preview_bucket', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'preview_object_path', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.order_files', 'preview_generated_at', 'UPDATE'
  ),
  'service_role has no direct Migration-47 application-table read or validation-write authority'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'original_object_path', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_submissions', 'service_code', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'public.services', 'allowed_mime_types', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'sha256_hex', 'UPDATE'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'preview_generated_at', 'UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'original_object_path', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'swiftpress_file_validation_owner', 'public.order_files', 'submission_id', 'UPDATE'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'storage.objects', 'bucket_id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'storage.objects', 'name', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'storage.buckets', 'id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_file_validation_owner', 'storage.buckets', 'public', 'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_validation_owner', 'storage.objects', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_validation_owner', 'storage.buckets', 'INSERT, UPDATE, DELETE'
  ),
  'dedicated validation owner has narrow application access and read-only Storage metadata access'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated', 'public.order_files', 'SELECT'
  )
  AND NOT has_table_privilege(
    'authenticated', 'public.order_files', 'UPDATE'
  )
  AND NOT has_table_privilege(
    'anon', 'public.order_files', 'SELECT'
  )
  AND NOT has_table_privilege(
    'anon', 'public.order_files', 'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated', 'public.order_submissions', 'SELECT'
  )
  AND NOT has_table_privilege(
    'anon', 'public.services', 'SELECT'
  ),
  'Migration 37 browser-facing application base-table lockdown remains intact'
);

SELECT ok(
  (
    SELECT
      NOT role_record.rolcanlogin
      AND NOT role_record.rolinherit
      AND NOT role_record.rolsuper
      AND NOT role_record.rolcreatedb
      AND NOT role_record.rolcreaterole
      AND NOT role_record.rolreplication
      AND NOT role_record.rolbypassrls
    FROM pg_catalog.pg_roles AS role_record
    WHERE role_record.rolname = 'swiftpress_function_owner'
  )
  AND NOT has_schema_privilege(
    'swiftpress_function_owner', 'public', 'CREATE'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.order_files', 'validation_status', 'UPDATE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polname IN (
      'order_files_file_validation_owner_select',
      'order_files_file_validation_owner_update',
      'order_submissions_file_validation_owner_select'
    )
      AND 'swiftpress_function_owner'::regrole::oid =
        ANY(policy_record.polroles)
  ),
  'shared protected owner remains restricted and is not added to validation-owner policies'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid = 'public.order_files'::regclass
      AND policy_record.polname IN (
        'order_files_file_validation_owner_select',
        'order_files_file_validation_owner_update'
      )
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_validation_owner'::regrole::oid
      ]::oid[]
  ),
  2::bigint,
  'the two dedicated order_files validation-owner RLS policies target only the dedicated role'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid = 'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_file_validation_owner_select'
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_validation_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the dedicated order_submissions validation-owner RLS policy targets only the dedicated role'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid = 'storage.objects'::regclass
      AND policy_record.polname =
        'storage_objects_file_validation_owner_select_private'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_validation_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the dedicated Storage read policy targets only the validation owner'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid = 'storage.buckets'::regclass
      AND policy_record.polname =
        'storage_buckets_file_validation_owner_select_private'
      AND policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_validation_owner'::regrole::oid
      ]::oid[]
  ),
  1::bigint,
  'the dedicated private Storage bucket read policy targets only the validation owner'
);

SELECT ok(
  to_regprocedure(
    'public.lock_branch_on_first_file()'
  ) IS NOT NULL
  AND to_regprocedure(
    'public.get_registered_customer_upload_context(uuid)'
  ) IS NOT NULL
  AND to_regprocedure(
    'public.can_delete_registered_customer_unregistered_storage_object(text)'
  ) IS NOT NULL
  AND to_regprocedure(
    'public.register_registered_customer_staged_file(text,text)'
  ) IS NOT NULL,
  'first-file branch locking upload-context staging-recovery and advisory-lock registration surfaces remain present'
);

-- ============================================================
-- TRANSACTION-CONTAINED CONFLICT-SAFE FIXTURES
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
    'B&W Print',
    true,
    true,
    true,
    true,
    20,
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
    'Photo Print',
    true,
    true,
    true,
    false,
    20,
    8192,
    ARRAY['jpg', 'jpeg', 'png'],
    ARRAY['image/jpeg', 'image/png'],
    'standard',
    'queue_based'
  )
ON CONFLICT (code)
DO UPDATE SET
  display_name = EXCLUDED.display_name,
  is_active = EXCLUDED.is_active,
  allows_registered_orders = EXCLUDED.allows_registered_orders,
  allows_walk_in_orders = EXCLUDED.allows_walk_in_orders,
  requires_afa = EXCLUDED.requires_afa,
  maximum_files = EXCLUDED.maximum_files,
  maximum_file_size_bytes = EXCLUDED.maximum_file_size_bytes,
  allowed_extensions = EXCLUDED.allowed_extensions,
  allowed_mime_types = EXCLUDED.allowed_mime_types,
  queue_lane = EXCLUDED.queue_lane,
  estimate_mode = EXCLUDED.estimate_mode;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000440001',
  'File Validation Branch 044',
  'File Validation Address 044',
  true
)
ON CONFLICT (id)
DO UPDATE SET
  name = EXCLUDED.name,
  address = EXCLUDED.address,
  is_active = true;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000440001';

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
  '00000000-0000-0000-0000-000000440002',
  'authenticated',
  'authenticated',
  'file-validation-customer-044@example.invalid',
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
  '00000000-0000-0000-0000-000000440002',
  'File Validation Customer 044',
  'customer',
  true
)
ON CONFLICT (id)
DO UPDATE SET
  full_name = EXCLUDED.full_name,
  role = 'customer',
  branch_id = NULL,
  is_active = true;

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash
)
VALUES (
  '00000000-0000-0000-0000-000000440003',
  '00000000-0000-0000-0000-000000440001',
  'file-validation-guest-token-hash-044'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  guest_session_id,
  service_code,
  order_type
)
VALUES
  ('00000000-0000-0000-0000-000000440101','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440102','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440103','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440104','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440105','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440106','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440107','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440108','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440109','00000000-0000-0000-0000-000000440001',NULL,'00000000-0000-0000-0000-000000440003','bw_print','walk_in'),
  ('00000000-0000-0000-0000-000000440110','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440111','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440112','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440113','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'bw_print','registered'),
  ('00000000-0000-0000-0000-000000440114','00000000-0000-0000-0000-000000440001','00000000-0000-0000-0000-000000440002',NULL,'photo_print','registered');

INSERT INTO public.order_files (
  id,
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
VALUES
  ('00000000-0000-0000-0000-000000440201','00000000-0000-0000-0000-000000440101',1,'registered','valid-044.pdf','application/pdf','pdf',1001,'order-files','test/044/original/valid'),
  ('00000000-0000-0000-0000-000000440202','00000000-0000-0000-0000-000000440102',1,'registered','invalid-044.pdf','application/pdf','pdf',1002,'order-files','test/044/original/invalid'),
  ('00000000-0000-0000-0000-000000440203','00000000-0000-0000-0000-000000440103',1,'registered','document-044.docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document','docx',1003,'order-files','test/044/original/docx'),
  ('00000000-0000-0000-0000-000000440204','00000000-0000-0000-0000-000000440104',1,'registered','deleted-044.pdf','application/pdf','pdf',1004,'order-files','test/044/original/deleted'),
  ('00000000-0000-0000-0000-000000440205','00000000-0000-0000-0000-000000440105',1,'registered','ordered-044.pdf','application/pdf','pdf',1005,'order-files','test/044/original/ordered'),
  ('00000000-0000-0000-0000-000000440206','00000000-0000-0000-0000-000000440106',1,'registered','converted-044.pdf','application/pdf','pdf',1006,'order-files','test/044/original/converted'),
  ('00000000-0000-0000-0000-000000440207','00000000-0000-0000-0000-000000440107',1,'registered','locked-044.pdf','application/pdf','pdf',1007,'order-files','test/044/original/locked'),
  ('00000000-0000-0000-0000-000000440208','00000000-0000-0000-0000-000000440108',1,'registered','unlocked-branch-044.pdf','application/pdf','pdf',1008,'order-files','test/044/original/unlocked-branch'),
  ('00000000-0000-0000-0000-000000440209','00000000-0000-0000-0000-000000440109',1,'walk_in_temporary','walk-in-044.pdf','application/pdf','pdf',1009,'order-files','test/044/original/walk-in'),
  ('00000000-0000-0000-0000-000000440210','00000000-0000-0000-0000-000000440110',1,'registered','invalid-owner-044.pdf','application/pdf','pdf',1010,'order-files','test/044/original/invalid-owner'),
  ('00000000-0000-0000-0000-000000440211','00000000-0000-0000-0000-000000440111',1,'registered','missing-bytes-044.pdf','application/pdf','pdf',1011,'order-files','test/044/original/missing-bytes'),
  ('00000000-0000-0000-0000-000000440212','00000000-0000-0000-0000-000000440112',1,'registered','integrity-044.pdf','application/pdf','pdf',1012,'order-files','test/044/original/integrity'),
  ('00000000-0000-0000-0000-000000440213','00000000-0000-0000-0000-000000440113',1,'registered','preview-044.pdf','application/pdf','pdf',1013,'order-files','test/044/original/preview'),
  ('00000000-0000-0000-0000-000000440214','00000000-0000-0000-0000-000000440114',1,'registered','inactive-service-044.jpg','image/jpeg','jpg',1014,'order-files','test/044/original/inactive-service');

UPDATE public.services
SET is_active = false
WHERE code = 'photo_print';

UPDATE public.order_files
SET
  deleted_at = pg_catalog.now(),
  deletion_reason = 'Test deletion'
WHERE id = '00000000-0000-0000-0000-000000440204';

UPDATE public.order_submissions
SET status = 'converted'::public.submission_status
WHERE id = '00000000-0000-0000-0000-000000440106';

UPDATE public.order_submissions
SET configuration_locked_at = pg_catalog.now()
WHERE id = '00000000-0000-0000-0000-000000440107';

UPDATE public.order_submissions
SET branch_locked_at = NULL
WHERE id = '00000000-0000-0000-0000-000000440108';

ALTER TABLE public.order_submissions
  DROP CONSTRAINT order_submissions_ownership_check;

UPDATE public.order_submissions
SET
  customer_id = NULL,
  guest_session_id = '00000000-0000-0000-0000-000000440003'
WHERE id = '00000000-0000-0000-0000-000000440110';

INSERT INTO public.orders (
  id,
  order_reference,
  submission_id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  status,
  queue_lane,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  confirmed_at
)
VALUES (
  '00000000-0000-0000-0000-000000440301',
  'ORD-VALIDATION-044',
  '00000000-0000-0000-0000-000000440105',
  '00000000-0000-0000-0000-000000440001',
  '00000000-0000-0000-0000-000000440002',
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  10.00,
  'File Validation Customer 044',
  'B&W Print',
  pg_catalog.now()
);

UPDATE public.order_files
SET order_id = '00000000-0000-0000-0000-000000440301'
WHERE id = '00000000-0000-0000-0000-000000440205';

INSERT INTO storage.buckets (
  id,
  name,
  public
)
VALUES
  ('validation-previews-044','validation-previews-044',false),
  ('public-previews-044','public-previews-044',true)
ON CONFLICT (id)
DO UPDATE SET public = EXCLUDED.public;

INSERT INTO storage.objects (
  id,
  bucket_id,
  name,
  owner,
  owner_id,
  metadata
)
SELECT
  pg_catalog.gen_random_uuid(),
  'order-files',
  object_name,
  '00000000-0000-0000-0000-000000440002'::uuid,
  '00000000-0000-0000-0000-000000440002',
  '{"mimetype":"application/pdf","size":"1024"}'::jsonb
FROM unnest(ARRAY[
  'test/044/original/valid',
  'test/044/original/invalid',
  'test/044/original/docx',
  'test/044/original/deleted',
  'test/044/original/ordered',
  'test/044/original/converted',
  'test/044/original/locked',
  'test/044/original/unlocked-branch',
  'test/044/original/walk-in',
  'test/044/original/invalid-owner',
  'test/044/original/integrity',
  'test/044/original/preview',
  'test/044/original/inactive-service'
]) AS fixture(object_name)
ON CONFLICT (bucket_id, name) DO NOTHING;

INSERT INTO storage.objects (
  id,
  bucket_id,
  name,
  metadata
)
VALUES
  (pg_catalog.gen_random_uuid(),'validation-previews-044','test/044/preview/docx.pdf','{"mimetype":"application/pdf","size":"512"}'::jsonb),
  (pg_catalog.gen_random_uuid(),'validation-previews-044','test/044/preview/pdf.pdf','{"mimetype":"application/pdf","size":"512"}'::jsonb),
  (pg_catalog.gen_random_uuid(),'public-previews-044','test/044/preview/public.pdf','{"mimetype":"application/pdf","size":"512"}'::jsonb)
ON CONFLICT (bucket_id, name) DO NOTHING;

CREATE TEMP TABLE immutable_file_snapshot_044
ON COMMIT DROP
AS
SELECT to_jsonb(file_record) - ARRAY[
  'sha256_hex',
  'page_count',
  'validation_status',
  'validation_message',
  'preview_bucket',
  'preview_object_path',
  'preview_generated_at',
  'updated_at'
]::text[] AS immutable_state
FROM public.order_files AS file_record
WHERE file_record.id =
  '00000000-0000-0000-0000-000000440201';

-- The backend caller may execute the validation RPC but cannot
-- directly bypass it through application-table UPDATE authority.
SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$
    UPDATE public.order_files
    SET validation_status = 'valid'::public.file_validation_status
    WHERE id = '00000000-0000-0000-0000-000000440201'
  $$,
  '42501',
  'permission denied for table order_files',
  'service_role direct validation UPDATE is denied'
);

RESET ROLE;

-- ============================================================
-- CONTEXT ELIGIBILITY AND MINIMIZATION
-- ============================================================

SET LOCAL ROLE service_role;

SELECT pg_catalog.set_config(
  'swiftpress_test.validation_context_044',
  public.get_registered_customer_file_validation_context(
    '00000000-0000-0000-0000-000000440201'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress_test.inactive_service_context_044',
  public.get_registered_customer_file_validation_context(
    '00000000-0000-0000-0000-000000440214'
  )::text,
  true
);

RESET ROLE;

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      pg_catalog.current_setting(
        'swiftpress_test.validation_context_044'
      )::jsonb
    ) AS key_record(key)
  ),
  ARRAY[
    'allowed_extensions',
    'allowed_mime_types',
    'extension',
    'file_id',
    'maximum_file_size_bytes',
    'mime_type',
    'original_bucket',
    'original_file_name',
    'original_object_path',
    'page_count',
    'preview_bucket',
    'preview_generated_at',
    'preview_object_path',
    'service_code',
    'sha256_hex',
    'size_bytes',
    'submission_id',
    'validation_message',
    'validation_status'
  ]::text[],
  'validation context returns exactly the approved JSON keys'
);

SELECT ok(
  NOT (
    pg_catalog.current_setting(
      'swiftpress_test.validation_context_044'
    )::jsonb ?| ARRAY[
      'customer_id',
      'customer_email',
      'customer_name',
      'profile',
      'auth_metadata',
      'signed_url',
      'public_url'
    ]
  ),
  'validation context exposes no customer identity Auth metadata or URL fields'
);

SELECT is(
  pg_catalog.current_setting(
    'swiftpress_test.inactive_service_context_044'
  )::jsonb ->> 'service_code',
  'photo_print',
  'an already registered file remains visible when its persisted service is currently inactive'
);

SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440209') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'walk-in file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440204') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'deleted file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440205') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'order-linked file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440206') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'non-draft submission file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440207') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'configuration-locked submission file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440208') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'missing branch-lock file is rejected'
);

SELECT throws_ok(
  $$ SELECT public.get_registered_customer_file_validation_context('00000000-0000-0000-0000-000000440210') $$,
  'P0002',
  'SwiftPress Registered-Customer file is not eligible for trusted validation',
  'structurally invalid Registered ownership is rejected'
);

RESET ROLE;

-- ============================================================
-- TERMINAL TRANSITIONS IDEMPOTENCY AND MUTATION BOUNDARY
-- ============================================================

SET LOCAL ROLE service_role;

SELECT lives_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440201',
    'test/044/original/valid',
    'valid',
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    2,
    NULL,
    NULL,
    NULL,
    NULL
  ) $$,
  'pending file can transition to valid with a valid lowercase SHA'
);

SELECT lives_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440202',
    'test/044/original/invalid',
    'invalid',
    NULL,
    NULL,
    'The file could not be read.',
    NULL,
    NULL,
    NULL
  ) $$,
  'pending file can transition to invalid without inventing a hash or page count'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','pending',NULL,NULL,NULL,NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress validation completion requires a terminal status',
  'pending to pending completion is rejected'
);

SELECT lives_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440201','test/044/original/valid','valid','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',2,NULL,NULL,NULL,NULL
  ) $$,
  'exact valid terminal replay is idempotent'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440201','test/044/original/valid','valid','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',3,NULL,NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress terminal file validation result cannot be rewritten',
  'same terminal status with conflicting metadata is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440201','test/044/original/valid','invalid','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',2,'Changed result',NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress terminal file validation result cannot be rewritten',
  'valid to invalid rewrite is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440202','test/044/original/invalid','valid',NULL,NULL,NULL,NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress terminal file validation result cannot be rewritten',
  'invalid to valid rewrite is rejected'
);

RESET ROLE;

SELECT is(
  (
    SELECT validation_status
    FROM public.order_files
    WHERE id = '00000000-0000-0000-0000-000000440201'
  ),
  'valid'::public.file_validation_status,
  'valid terminal status is persisted authoritatively'
);

SELECT is(
  (
    SELECT validation_status
    FROM public.order_files
    WHERE id = '00000000-0000-0000-0000-000000440202'
  ),
  'invalid'::public.file_validation_status,
  'invalid terminal status is persisted authoritatively'
);

SELECT is(
  (
    SELECT to_jsonb(file_record) - ARRAY[
      'sha256_hex','page_count','validation_status','validation_message',
      'preview_bucket','preview_object_path','preview_generated_at','updated_at'
    ]::text[]
    FROM public.order_files AS file_record
    WHERE file_record.id =
      '00000000-0000-0000-0000-000000440201'
  ),
  (
    SELECT immutable_state
    FROM immutable_file_snapshot_044
  ),
  'completion preserves every immutable file identity and registration column'
);

-- ============================================================
-- STORAGE RESULT INTEGRITY AND DOCX PREVIEW CONTRACT
-- ============================================================

SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440211','test/044/original/missing-bytes','invalid',NULL,NULL,'Missing bytes',NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress original Storage object no longer exists',
  'missing original Storage bytes block completion'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/stale','valid',NULL,NULL,NULL,NULL,NULL,NULL
  ) $$,
  '55000',
  'SwiftPress original Storage object identity changed before validation completion',
  'stale expected original object identity blocks completion'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','valid','ABCDEF',NULL,NULL,NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress SHA-256 must be 64 lowercase hexadecimal characters',
  'malformed SHA is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','valid',NULL,0,NULL,NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress page count must be positive when supplied',
  'zero page count is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','valid',NULL,-1,NULL,NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress page count must be positive when supplied',
  'negative page count is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','invalid',NULL,NULL,'   ',NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress invalid files require a safe nonblank validation message',
  'invalid result requires a nonblank validation message'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440212','test/044/original/integrity','valid',NULL,NULL,'Not valid',NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress valid files cannot store an invalid-result message',
  'valid result cannot store an invalid-result message'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440213','test/044/original/preview','valid',NULL,NULL,NULL,'validation-previews-044',NULL,NULL
  ) $$,
  '22023',
  'SwiftPress preview metadata must be supplied as a complete set',
  'partial preview metadata is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440213','test/044/original/preview','valid',NULL,NULL,NULL,'validation-previews-044','test/044/preview/missing.pdf','2026-08-12 00:00:00+00'
  ) $$,
  '22023',
  'SwiftPress preview Storage object does not exist',
  'nonexistent preview object is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440213','test/044/original/preview','valid',NULL,NULL,NULL,'public-previews-044','test/044/preview/public.pdf','2026-08-12 00:00:00+00'
  ) $$,
  '22023',
  'SwiftPress preview Storage bucket is missing or public',
  'public preview bucket is rejected'
);

SELECT throws_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440203','test/044/original/docx','valid',NULL,2,NULL,NULL,NULL,NULL
  ) $$,
  '22023',
  'SwiftPress valid DOCX files require generated preview metadata',
  'valid DOCX cannot complete without generated preview metadata'
);

SELECT lives_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440203','test/044/original/docx','valid','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',2,NULL,'validation-previews-044','test/044/preview/docx.pdf','2026-08-12 00:00:00+00'
  ) $$,
  'valid DOCX completes with an existing private generated preview'
);

SELECT lives_ok(
  $$ SELECT public.complete_registered_customer_file_validation(
    '00000000-0000-0000-0000-000000440213','test/044/original/preview','valid',NULL,NULL,NULL,'validation-previews-044','test/044/preview/pdf.pdf','2026-08-12 00:00:00+00'
  ) $$,
  'non-DOCX file may use valid private preview metadata without being forced to create one'
);

RESET ROLE;

SELECT is(
  (
    SELECT count(*)
    FROM public.file_analyses
    WHERE file_id IN (
      '00000000-0000-0000-0000-000000440201',
      '00000000-0000-0000-0000-000000440202',
      '00000000-0000-0000-0000-000000440203',
      '00000000-0000-0000-0000-000000440213'
    )
  ),
  0::bigint,
  'validation completion creates zero file_analyses rows'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.id = page_record.file_analysis_id
    WHERE analysis_record.file_id IN (
      '00000000-0000-0000-0000-000000440201',
      '00000000-0000-0000-0000-000000440202',
      '00000000-0000-0000-0000-000000440203',
      '00000000-0000-0000-0000-000000440213'
    )
  ),
  0::bigint,
  'validation completion creates zero file_page_analyses rows'
);

SELECT * FROM finish();

ROLLBACK;
