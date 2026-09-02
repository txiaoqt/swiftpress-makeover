BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION, OWNER, ACL, AND LEAST-PRIVILEGE CONTRACT
-- ============================================================

SELECT ok(
  pg_catalog.to_regprocedure(
    'public.get_registered_customer_file_analysis_state(uuid)'
  ) IS NOT NULL,
  'the exact AFA state-read function exists'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname =
        'get_registered_customer_file_analysis_state'
  ),
  1::bigint,
  'the AFA state-read name has no unintended overload'
);

SELECT ok(
  (
    SELECT function_record.prorettype = 'jsonb'::regtype
      AND function_record.provolatile = 's'
      AND function_record.prosecdef
      AND pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_file_analysis_owner'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_state(uuid)'::regprocedure
  ),
  'the state read returns jsonb and is STABLE SECURITY DEFINER with the dedicated owner and safe search path'
);

SELECT ok(
  has_function_privilege(
    'service_role',
    'public.get_registered_customer_file_analysis_state(uuid)',
    'EXECUTE'
  ),
  'service_role may execute the AFA state read'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_file_analysis_state(uuid)',
    'EXECUTE'
  ),
  'anon may not execute the AFA state read'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.get_registered_customer_file_analysis_state(uuid)',
    'EXECUTE'
  ),
  'authenticated may not execute the AFA state read'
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
    ) AS acl_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_state(uuid)'::regprocedure
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC may not execute the AFA state read'
);

SELECT ok(
  NOT has_table_privilege(
    'service_role', 'public.file_analyses', 'SELECT'
  )
  AND NOT has_any_column_privilege(
    'service_role', 'public.file_analyses', 'SELECT'
  ),
  'service_role still cannot directly SELECT file_analyses'
);

SELECT ok(
  NOT has_table_privilege(
    'service_role', 'public.file_page_analyses', 'SELECT'
  )
  AND NOT has_any_column_privilege(
    'service_role', 'public.file_page_analyses', 'SELECT'
  ),
  'service_role still cannot directly SELECT file_page_analyses'
);

SELECT ok(
  (
    SELECT NOT role_record.rolcanlogin
      AND NOT role_record.rolinherit
      AND NOT role_record.rolsuper
      AND NOT role_record.rolcreatedb
      AND NOT role_record.rolcreaterole
      AND NOT role_record.rolreplication
      AND NOT role_record.rolbypassrls
    FROM pg_catalog.pg_roles AS role_record
    WHERE role_record.rolname = 'swiftpress_file_analysis_owner'
  )
  AND NOT has_schema_privilege(
    'swiftpress_file_analysis_owner', 'public', 'CREATE'
  ),
  'the AFA owner retains all restrictive attributes and no persistent public CREATE'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_file_analysis_owner'::regrole
      OR membership_record.member =
        'swiftpress_file_analysis_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  'the AFA owner retains no unsafe inherited or settable membership'
);

SELECT is(
  (
    SELECT count(*)
    FROM (VALUES
      ('public.queue_registered_customer_file_analysis(uuid)'),
      ('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'),
      ('public.renew_registered_customer_file_analysis_lease(uuid,text,integer)'),
      ('public.recover_stale_registered_customer_file_analyses(integer,integer)'),
      ('public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)'),
      ('public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)'),
      ('public.release_registered_customer_file_analysis_attempt(uuid,text)')
    ) AS expected(function_identity)
    WHERE pg_catalog.to_regprocedure(expected.function_identity) IS NOT NULL
      AND has_function_privilege(
        'service_role', expected.function_identity, 'EXECUTE'
      )
  ),
  7::bigint,
  'queue and all six durable service-role AFA worker RPCs remain present and executable'
);

SELECT ok(
  (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.file_analyses'::regclass
  )
  AND (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.file_page_analyses'::regclass
  ),
  'RLS remains enabled on both AFA tables'
);

-- ============================================================
-- TRANSACTION-CONTAINED REGISTERED-CUSTOMER FIXTURES
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000470001',
  'AFA State Read Branch 047',
  'AFA State Read Address 047',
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
  '00000000-0000-0000-0000-000000470002',
  'authenticated',
  'authenticated',
  'afa-state-customer-047@example.invalid',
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
  '00000000-0000-0000-0000-000000470002',
  'AFA State Customer 047',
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
  guest_session_id,
  service_code,
  order_type,
  status,
  branch_locked_at,
  configuration_locked_at
)
VALUES
  ('00000000-0000-0000-0000-000000470101','00000000-0000-0000-0000-000000470001','00000000-0000-0000-0000-000000470002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000470102','00000000-0000-0000-0000-000000470001','00000000-0000-0000-0000-000000470002',NULL,'book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000470103','00000000-0000-0000-0000-000000470001','00000000-0000-0000-0000-000000470002',NULL,'book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000470104','00000000-0000-0000-0000-000000470001','00000000-0000-0000-0000-000000470002',NULL,'book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000470105','00000000-0000-0000-0000-000000470001','00000000-0000-0000-0000-000000470002',NULL,'book_binding','registered','draft',pg_catalog.now(),NULL);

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
  original_object_path,
  page_count,
  validation_status
)
VALUES
  ('00000000-0000-0000-0000-000000470201','00000000-0000-0000-0000-000000470101',1,'registered','queued-bw-047.pdf','application/pdf','pdf',1000,'order-files','test/047/queued-bw',2,'valid'),
  ('00000000-0000-0000-0000-000000470202','00000000-0000-0000-0000-000000470102',1,'registered','processing-book-047.pdf','application/pdf','pdf',1000,'order-files','test/047/processing-book',3,'valid'),
  ('00000000-0000-0000-0000-000000470203','00000000-0000-0000-0000-000000470103',1,'registered','completed-book-047.pdf','application/pdf','pdf',1000,'order-files','test/047/completed-book',4,'valid'),
  ('00000000-0000-0000-0000-000000470204','00000000-0000-0000-0000-000000470104',1,'registered','failed-book-047.pdf','application/pdf','pdf',1000,'order-files','test/047/failed-book',5,'valid'),
  ('00000000-0000-0000-0000-000000470205','00000000-0000-0000-0000-000000470105',1,'registered','locked-book-047.pdf','application/pdf','pdf',1000,'order-files','test/047/locked-book',6,'valid');

INSERT INTO public.file_analyses (
  id,
  file_id,
  service_code,
  status
)
VALUES
  ('00000000-0000-0000-0000-000000470301','00000000-0000-0000-0000-000000470201','bw_print','queued'),
  ('00000000-0000-0000-0000-000000470302','00000000-0000-0000-0000-000000470202','book_binding','queued'),
  ('00000000-0000-0000-0000-000000470303','00000000-0000-0000-0000-000000470203','book_binding','queued'),
  ('00000000-0000-0000-0000-000000470304','00000000-0000-0000-0000-000000470204','book_binding','queued'),
  ('00000000-0000-0000-0000-000000470305','00000000-0000-0000-0000-000000470205','book_binding','queued');

SET LOCAL ROLE service_role;

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-state-worker-processing-047','afa-state-engine-047','book_binding',120,3
);

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-state-worker-completed-047','afa-state-engine-047','book_binding',120,3
);

SELECT public.complete_registered_customer_file_analysis_attempt(
  '00000000-0000-0000-0000-000000470303',
  'afa-state-worker-completed-047',
  4,
  '{"kind":"book-binding-complete","source":"afa-047"}'::jsonb,
  '[]'::jsonb
);

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-state-worker-failed-047','afa-state-engine-047','book_binding',120,3
);

SELECT public.fail_registered_customer_file_analysis_attempt(
  '00000000-0000-0000-0000-000000470304',
  'afa-state-worker-failed-047',
  'analyzer_unreadable',
  'The analyzer could not interpret this document.'
);

RESET ROLE;

UPDATE public.order_submissions
SET configuration_locked_at = pg_catalog.now()
WHERE id = '00000000-0000-0000-0000-000000470105';

CREATE TEMP TABLE afa_state_before_read AS
SELECT
  analysis_record.id,
  analysis_record.status,
  analysis_record.engine_version,
  analysis_record.total_pages,
  analysis_record.summary,
  analysis_record.error_code,
  analysis_record.error_message,
  analysis_record.started_at,
  analysis_record.completed_at
FROM public.file_analyses AS analysis_record
WHERE analysis_record.id IN (
  '00000000-0000-0000-0000-000000470301',
  '00000000-0000-0000-0000-000000470302',
  '00000000-0000-0000-0000-000000470303',
  '00000000-0000-0000-0000-000000470304'
);

CREATE TEMP TABLE afa_page_count_before_read AS
SELECT count(*) AS row_count
FROM public.file_page_analyses;

-- ============================================================
-- INPUT, FAILURE, RUNTIME, AND MINIMIZATION CONTRACT
-- ============================================================

SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_state(NULL::uuid)$$,
  '22004',
  'SwiftPress analysis identifier must not be NULL',
  'NULL analysis identifiers are rejected explicitly'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_state('00000000-0000-0000-0000-000000479999')$$,
  'P0002',
  'SwiftPress Registered-Customer file analysis state is unavailable',
  'unknown analysis identifiers fail closed'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_state('00000000-0000-0000-0000-000000470305')$$,
  'P0002',
  'SwiftPress Registered-Customer file analysis state is unavailable',
  'configuration-locked analyses fail closed without existence disclosure'
);

SELECT ok(
  (
    SELECT state_record.state ?& ARRAY[
      'analysis_id',
      'file_id',
      'service_code',
      'status',
      'engine_version',
      'validated_page_count',
      'total_pages',
      'summary',
      'error_code',
      'error_message',
      'started_at',
      'completed_at',
      'page_analysis_count'
    ]
    FROM (
      SELECT public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470301'
      ) AS state
    ) AS state_record
  ),
  'queued B&W state returns every approved recovery key without coverage-tier configuration'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470301'
      )
    ) AS key_record(key)
  ),
  ARRAY[
    'analysis_id',
    'completed_at',
    'engine_version',
    'error_code',
    'error_message',
    'file_id',
    'page_analysis_count',
    'service_code',
    'started_at',
    'status',
    'summary',
    'total_pages',
    'validated_page_count'
  ]::text[],
  'the response contains exactly the approved minimized recovery keys'
);

SELECT ok(
  NOT public.get_registered_customer_file_analysis_state(
    '00000000-0000-0000-0000-000000470301'
  ) ?| ARRAY[
    'submission_id',
    'customer_id',
    'email',
    'full_name',
    'profile',
    'auth_metadata',
    'guest_session_id',
    'payment',
    'payment_details',
    'price',
    'pricing',
    'subtotal_amount',
    'total_amount',
    'claim_token',
    'claim_pin',
    'signed_url',
    'original_bucket',
    'original_object_path',
    'preview_bucket',
    'preview_object_path'
  ],
  'the response exposes no PII pricing payment claim credential or private Storage data'
);

SELECT ok(
  (
    SELECT state_record.state ->> 'analysis_id' =
        '00000000-0000-0000-0000-000000470301'
      AND state_record.state ->> 'file_id' =
        '00000000-0000-0000-0000-000000470201'
      AND state_record.state ->> 'service_code' = 'bw_print'
      AND state_record.state ->> 'status' = 'queued'
      AND (state_record.state ->> 'validated_page_count')::integer = 2
      AND state_record.state -> 'total_pages' = 'null'::jsonb
      AND (state_record.state ->> 'page_analysis_count')::bigint = 0
    FROM (
      SELECT public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470301'
      ) AS state
    ) AS state_record
  ),
  'queued state preserves analysis file service and trusted validation binding without fabricating totals or page rows'
);

SELECT ok(
  (
    SELECT state_record.state ->> 'status' = 'processing'
      AND state_record.state ->> 'engine_version' =
        'afa-state-engine-047'
      AND state_record.state -> 'started_at' <> 'null'::jsonb
      AND state_record.state -> 'completed_at' = 'null'::jsonb
      AND (state_record.state ->> 'validated_page_count')::integer = 3
    FROM (
      SELECT public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470302'
      ) AS state
    ) AS state_record
  ),
  'processing state preserves its engine version start timestamp and trusted page count'
);

SELECT ok(
  (
    SELECT state_record.state ->> 'status' = 'completed'
      AND (state_record.state ->> 'validated_page_count')::integer = 4
      AND (state_record.state ->> 'total_pages')::integer = 4
      AND state_record.state -> 'summary' =
        '{"kind":"book-binding-complete","source":"afa-047"}'::jsonb
      AND state_record.state -> 'completed_at' <> 'null'::jsonb
      AND (state_record.state ->> 'page_analysis_count')::bigint = 0
    FROM (
      SELECT public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470303'
      ) AS state
    ) AS state_record
  ),
  'completed Book Binding state remains readable with trusted totals summary timestamp and zero page classifications'
);

SELECT ok(
  (
    SELECT state_record.state ->> 'status' = 'failed'
      AND state_record.state ->> 'error_code' =
        'analyzer_unreadable'
      AND state_record.state ->> 'error_message' =
        'The analyzer could not interpret this document.'
      AND state_record.state -> 'completed_at' <> 'null'::jsonb
      AND (state_record.state ->> 'page_analysis_count')::bigint = 0
    FROM (
      SELECT public.get_registered_customer_file_analysis_state(
        '00000000-0000-0000-0000-000000470304'
      ) AS state
    ) AS state_record
  ),
  'failed state remains readable with safe persisted error data and no fabricated page rows'
);

RESET ROLE;

SELECT is(
  (
    SELECT count(*)
    FROM afa_state_before_read AS before_record
    JOIN public.file_analyses AS after_record
      ON after_record.id = before_record.id
    WHERE after_record.status = before_record.status
      AND after_record.engine_version IS NOT DISTINCT FROM
        before_record.engine_version
      AND after_record.total_pages IS NOT DISTINCT FROM
        before_record.total_pages
      AND after_record.summary = before_record.summary
      AND after_record.error_code IS NOT DISTINCT FROM
        before_record.error_code
      AND after_record.error_message IS NOT DISTINCT FROM
        before_record.error_message
      AND after_record.started_at IS NOT DISTINCT FROM
        before_record.started_at
      AND after_record.completed_at IS NOT DISTINCT FROM
        before_record.completed_at
  ),
  4::bigint,
  'state reads do not change any tested AFA lifecycle state or persisted result'
);

SELECT is(
  (SELECT count(*) FROM public.file_page_analyses),
  (SELECT row_count FROM afa_page_count_before_read),
  'state reads create or modify no file_page_analyses rows'
);

SELECT * FROM finish();

ROLLBACK;
