BEGIN;
SELECT plan(29);

SELECT has_function(
  'public',
  'get_canonical_artifact_for_secure_viewer',
  ARRAY['uuid'],
  'canonical secure viewer resolver exists with the approved signature'
);
SELECT is(
  (SELECT pg_catalog.pg_get_function_identity_arguments(function_record.oid)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  'p_file_id uuid',
  'resolver has exactly one UUID file identifier parameter'
);
SELECT is(
  (SELECT function_record.prorettype::regtype::text
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  'jsonb',
  'resolver returns one trusted JSONB artifact identity'
);
SELECT ok(
  (SELECT function_record.prosecdef
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  'resolver is SECURITY DEFINER'
);
SELECT is(
  (SELECT function_record.provolatile
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  's'::"char",
  'resolver is STABLE and read-only'
);
SELECT is(
  (SELECT function_record.proconfig
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  ARRAY['search_path=pg_catalog']::text[],
  'resolver has the exact safe search path'
);
SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid = 'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure),
  'swiftpress_registered_order_owner',
  'resolver uses the isolated Registered-order owner'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS privilege_record
    WHERE function_record.oid =
      'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the server-only resolver'
);
SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_canonical_artifact_for_secure_viewer(uuid)',
    'EXECUTE'
  ),
  'anon cannot execute the server-only resolver'
);
SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.get_canonical_artifact_for_secure_viewer(uuid)',
    'EXECUTE'
  ),
  'authenticated cannot execute the server-only resolver'
);
SELECT ok(
  has_function_privilege(
    'service_role',
    'public.get_canonical_artifact_for_secure_viewer(uuid)',
    'EXECUTE'
  ),
  'service_role can execute the resolver'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS privilege_record
    WHERE function_record.oid =
      'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure
      AND privilege_record.grantee =
        (SELECT role_record.oid FROM pg_catalog.pg_roles AS role_record
         WHERE role_record.rolname = 'service_role')
      AND privilege_record.privilege_type = 'EXECUTE'
      AND privilege_record.is_grantable
  ),
  'service_role cannot delegate resolver execution'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.order_files', 'SELECT'),
  'anon receives no direct order_files SELECT privilege'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'public.order_files', 'SELECT'),
  'authenticated receives no direct order_files SELECT privilege'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS table_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = table_record.relnamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        table_record.relacl,
        pg_catalog.acldefault('r', table_record.relowner)
      )
    ) AS privilege_record
    LEFT JOIN pg_catalog.pg_roles AS grantee_role
      ON grantee_role.oid = privilege_record.grantee
    WHERE namespace_record.nspname = 'public'
      AND table_record.relname = 'order_files'
      AND (
        privilege_record.grantee = 0
        OR grantee_role.rolname IN ('anon', 'authenticated')
      )
  ),
  'resolver introduces no broad browser-facing order_files table grant'
);
SELECT is(
  (SELECT count(*)
   FROM information_schema.column_privileges AS column_privilege
   WHERE column_privilege.table_schema = 'public'
     AND column_privilege.table_name = 'order_files'
     AND column_privilege.grantee IN ('PUBLIC', 'anon', 'authenticated')),
  0::bigint,
  'browser roles receive no order_files column privilege'
);
SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid = 'public.order_files'::regclass
      AND policy_record.polname =
        'order_files_canonical_secure_viewer_owner_select'
      AND policy_record.polroles = ARRAY[
        (SELECT role_record.oid FROM pg_catalog.pg_roles AS role_record
         WHERE role_record.rolname = 'swiftpress_registered_order_owner')
      ]::oid[]
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%swiftpress_is_service_role_request()%canonical_sha256_hex IS NOT NULL%'
      AND pg_catalog.pg_get_expr(
        policy_record.polqual,
        policy_record.polrelid
      ) LIKE '%walk_in_temporary%pricing_snapshot%'
  ),
  'resolver owner RLS is limited to service-role trusted Registered or snapshot-bound Guest canonical rows'
);
SELECT is(
  (SELECT count(*)
   FROM information_schema.tables
   WHERE table_schema = 'public'
     AND table_type = 'BASE TABLE'),
  40::bigint,
  'secure viewer resolver creates no table 41'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES (
  '00000000-0000-0000-0000-000000570001',
  'Canonical Viewer Branch 057',
  'Canonical Viewer Address 057',
  true
);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000570011',
  'authenticated',
  'authenticated',
  'canonical-viewer-057@example.invalid',
  '',
  now(),
  '{}',
  '{}',
  now(),
  now()
);

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES (
  '00000000-0000-0000-0000-000000570011',
  'Canonical Viewer Customer 057',
  'customer',
  NULL,
  true
);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status, paper_size,
  quantity, book_title_line_count, book_name_count, subtotal_amount,
  finishing_amount, addon_amount, total_amount, branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000570101',
  '00000000-0000-0000-0000-000000570001',
  '00000000-0000-0000-0000-000000570011',
  'book_binding',
  'registered',
  'draft',
  'short',
  1,
  2,
  1,
  0,
  0,
  0,
  0,
  now()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, preview_bucket, preview_object_path,
  preview_generated_at, page_count, validation_status
) VALUES
  (
    '00000000-0000-0000-0000-000000570201',
    '00000000-0000-0000-0000-000000570101',
    1,
    'registered',
    'direct-057.pdf',
    'application/pdf',
    'pdf',
    2048,
    repeat('a', 64),
    repeat('a', 64),
    'order-files',
    'test/057/direct.pdf',
    NULL,
    NULL,
    NULL,
    4,
    'valid'
  ),
  (
    '00000000-0000-0000-0000-000000570202',
    '00000000-0000-0000-0000-000000570101',
    2,
    'registered',
    'converted-057.docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'docx',
    4096,
    repeat('b', 64),
    repeat('c', 64),
    'order-files',
    'test/057/original.docx',
    'order-files',
    'validation-previews/test/057/generated.pdf',
    now(),
    7,
    'valid'
  ),
  (
    '00000000-0000-0000-0000-000000570203',
    '00000000-0000-0000-0000-000000570101',
    3,
    'registered',
    'untrusted-057.pdf',
    'application/pdf',
    'pdf',
    1024,
    repeat('d', 64),
    NULL,
    'order-files',
    'test/057/untrusted.pdf',
    NULL,
    NULL,
    NULL,
    1,
    'valid'
  );

SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$SELECT public.get_canonical_artifact_for_secure_viewer(NULL)$$,
  '22004',
  'SwiftPress canonical artifact identifier must not be NULL',
  'resolver rejects a NULL file identifier'
);
SELECT throws_ok(
  $$SELECT public.get_canonical_artifact_for_secure_viewer('00000000-0000-0000-0000-000000579999')$$,
  'P0002',
  'SwiftPress canonical viewer artifact is unavailable',
  'resolver fails closed for a missing file identifier'
);
SELECT throws_ok(
  $$SELECT public.get_canonical_artifact_for_secure_viewer('00000000-0000-0000-0000-000000570203')$$,
  'P0002',
  'SwiftPress canonical viewer artifact is unavailable',
  'resolver fails closed when the canonical fingerprint is unavailable'
);

SELECT is(
  pg_catalog.jsonb_typeof(
    public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570201'
    )
  ),
  'object',
  'resolver returns one JSON object'
);
SELECT is(
  ARRAY(
    SELECT key_record.key
    FROM pg_catalog.jsonb_object_keys(
      public.get_canonical_artifact_for_secure_viewer(
        '00000000-0000-0000-0000-000000570201'
      )
    ) AS key_record(key)
    ORDER BY key_record.key
  ),
  ARRAY[
    'canonical_sha256_hex', 'extension', 'id', 'mime_type',
    'original_bucket', 'original_object_path', 'page_count',
    'preview_bucket', 'preview_object_path', 'sha256_hex'
  ]::text[],
  'resolver returns exactly the server route artifact fields'
);
SELECT ok(
  pg_catalog.jsonb_typeof(
    public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570201'
    )->'id'
  ) = 'string'
  AND pg_catalog.jsonb_typeof(
    public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570201'
    )->'canonical_sha256_hex'
  ) = 'string'
  AND pg_catalog.jsonb_typeof(
    public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570201'
    )->'page_count'
  ) = 'number'
  AND pg_catalog.jsonb_typeof(
    public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570201'
    )->'preview_object_path'
  ) = 'null',
  'resolver field types distinguish text, numeric, and nullable metadata'
);
SELECT is(
  public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570201'
  ),
  pg_catalog.jsonb_build_object(
    'id', '00000000-0000-0000-0000-000000570201',
    'extension', 'pdf',
    'mime_type', 'application/pdf',
    'sha256_hex', repeat('a', 64),
    'canonical_sha256_hex', repeat('a', 64),
    'original_bucket', 'order-files',
    'original_object_path', 'test/057/direct.pdf',
    'preview_bucket', NULL,
    'preview_object_path', NULL,
    'page_count', 4
  ),
  'direct PDF resolver metadata is exact'
);
SELECT is(
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570201'
  )->>'canonical_sha256_hex'),
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570201'
  )->>'sha256_hex'),
  'direct PDF canonical identity is its original PDF fingerprint'
);
SELECT is(
  pg_catalog.jsonb_build_object(
    'extension', public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570202'
    )->>'extension',
    'canonical_sha256_hex', public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570202'
    )->>'canonical_sha256_hex',
    'preview_bucket', public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570202'
    )->>'preview_bucket',
    'preview_object_path', public.get_canonical_artifact_for_secure_viewer(
      '00000000-0000-0000-0000-000000570202'
    )->>'preview_object_path'
  ),
  pg_catalog.jsonb_build_object(
    'extension', 'docx',
    'canonical_sha256_hex', repeat('c', 64),
    'preview_bucket', 'order-files',
    'preview_object_path', 'validation-previews/test/057/generated.pdf'
  ),
  'DOCX resolver returns the generated PDF identity required by the server route'
);
SELECT isnt(
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570202'
  )->>'preview_object_path'),
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570202'
  )->>'original_object_path'),
  'DOCX generated PDF path is distinct from the original DOCX path'
);
SELECT isnt(
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570202'
  )->>'canonical_sha256_hex'),
  (public.get_canonical_artifact_for_secure_viewer(
    '00000000-0000-0000-0000-000000570202'
  )->>'sha256_hex'),
  'DOCX generated PDF fingerprint is distinct from the original DOCX fingerprint'
);

SELECT * FROM finish();
ROLLBACK;
