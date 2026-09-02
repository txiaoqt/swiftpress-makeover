BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION CATALOG, ACL, RLS, AND LEAST PRIVILEGE
-- ============================================================

SELECT ok(
  pg_catalog.to_regprocedure(
    'public.get_registered_customer_file_analysis_results(uuid)'
  ) IS NOT NULL,
  'the exact Registered-Customer AFA result-read function exists'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname =
        'get_registered_customer_file_analysis_results'
  ),
  1::bigint,
  'the AFA result-read name has no unintended overload'
);

SELECT ok(
  (
    SELECT function_record.prorettype = 'jsonb'::regtype
      AND function_record.provolatile = 's'
      AND function_record.prosecdef
      AND pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_function_owner'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_results(uuid)'::regprocedure
  ),
  'the result read returns jsonb and is STABLE SECURITY DEFINER with the shared protected owner and safe search path'
);

SELECT ok(
  (
    SELECT pg_catalog.pg_get_functiondef(function_record.oid)
      !~* '[[:space:]](INSERT|UPDATE|DELETE|MERGE)[[:space:]]'
      AND pg_catalog.pg_get_functiondef(function_record.oid)
        !~* 'coverage_tiers|document_print_rates|submission_cost_items|payments|queue_entries|order_estimates'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_results(uuid)'::regprocedure
  ),
  'the read function contains no mutation pricing or live B&W/Colored classification dependency'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.get_registered_customer_file_analysis_results(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_file_analysis_results(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_registered_customer_file_analysis_results(uuid)',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_results(uuid)'::regprocedure
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'authenticated alone among API roles may execute the customer AFA result read'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      (
        'file_analyses_protected_owner_select_registered_setup',
        'public.file_analyses'::regclass
      ),
      (
        'file_page_analyses_protected_owner_select_registered_setup',
        'public.file_page_analyses'::regclass
      )
    ) AS expected(policy_name, relation_id)
    JOIN pg_catalog.pg_policy AS policy_record
      ON policy_record.polname = expected.policy_name
     AND policy_record.polrelid = expected.relation_id
    WHERE policy_record.polcmd = 'r'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  ),
  2::bigint,
  'the exact two new SELECT policies target only swiftpress_function_owner'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polname IN (
      'file_analyses_file_analysis_owner_select',
      'file_analyses_file_analysis_owner_insert',
      'file_analyses_file_analysis_owner_update',
      'file_page_analyses_file_analysis_owner_select',
      'file_page_analyses_file_analysis_owner_insert'
    )
  ),
  5::bigint,
  'all five Migration 48 AFA-owner policies remain intact'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polname IN (
      'order_submissions_protected_owner_select_registered_customer',
      'order_files_protected_owner_select_registered_setup'
    )
  ),
  2::bigint,
  'the existing caller-owned submission and mutable-setup file policies remain intact'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'file_id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'service_code', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'status', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'total_pages', 'SELECT'
  ),
  'the shared protected owner has every required file_analyses column read'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'file_analysis_id', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'page_number', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'tier_code_snapshot', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'tier_name_snapshot', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'has_graphic', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'black_coverage_pct', 'SELECT'
  )
  AND has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'colored_coverage_pct', 'SELECT'
  ),
  'the shared protected owner has every required page-result column read'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'INSERT, UPDATE'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'INSERT, UPDATE'
  ),
  'the shared protected owner has no AFA table-level SELECT or direct mutation authority'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'engine_version', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'summary', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'error_code', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'error_message', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_page_analyses', 'coverage_tier_id', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'worker_id', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'lease_expires_at', 'SELECT'
  )
  AND NOT has_column_privilege(
    'swiftpress_function_owner', 'public.file_analyses', 'attempt_count', 'SELECT'
  ),
  'the customer projection owner has only its cumulative safe reader inputs and cannot read worker internals'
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
    WHERE role_record.rolname = 'swiftpress_function_owner'
  )
  AND NOT has_schema_privilege(
    'swiftpress_function_owner', 'public', 'CREATE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid = 'swiftpress_function_owner'::regrole
      OR membership_record.member = 'swiftpress_function_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  'the shared protected owner remains restrictive with no persistent CREATE or unsafe membership'
);

CREATE TEMP TABLE application_tables_048 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO application_tables_048 (table_name)
VALUES
  ('branches'), ('profiles'), ('shop_settings'), ('services'),
  ('coverage_tiers'), ('photo_print_options'), ('finishing_options'),
  ('inventory_items'), ('document_print_rates'), ('book_binding_rates'),
  ('photo_print_rates'), ('finishing_rates'), ('tarpaulin_settings'),
  ('tarpaulin_sizes'), ('tarpaulin_materials'), ('tarpaulin_rates'),
  ('tarpaulin_addon_options'), ('tarpaulin_addon_rates'), ('etc_baselines'),
  ('guest_sessions'), ('order_submissions'), ('orders'), ('order_files'),
  ('submission_finishing_items'), ('submission_tarpaulin_details'),
  ('submission_tarpaulin_addons'), ('file_analyses'),
  ('file_page_analyses'), ('submission_cost_items'), ('payments'),
  ('queue_entries'), ('order_estimates'), ('order_status_history'),
  ('claim_tokens'), ('release_records'), ('notifications'),
  ('push_subscriptions'), ('branch_inventory'), ('inventory_usage_rules'),
  ('inventory_transactions');

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM application_tables_048 AS table_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.nspname = 'public'
    JOIN pg_catalog.pg_class AS relation_record
      ON relation_record.relnamespace = namespace_record.oid
     AND relation_record.relname = table_record.table_name
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        relation_record.relacl,
        pg_catalog.acldefault('r', relation_record.relowner)
      )
    ) AS acl_record
    LEFT JOIN pg_catalog.pg_roles AS grantee_role
      ON grantee_role.oid = acl_record.grantee
    WHERE acl_record.grantee = 0
      OR grantee_role.rolname IN ('anon', 'authenticated')
  ),
  0::bigint,
  'PUBLIC anon and authenticated retain zero direct application-table ACLs'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM information_schema.column_privileges AS column_privilege
    JOIN application_tables_048 AS table_record
      ON table_record.table_name = column_privilege.table_name
    WHERE column_privilege.table_schema = 'public'
      AND column_privilege.grantee IN (
        'PUBLIC', 'anon', 'authenticated'
      )
  ),
  0::bigint,
  'PUBLIC anon and authenticated retain zero direct application-column privileges'
);

SELECT ok(
  NOT has_table_privilege(
    'service_role', 'public.file_analyses', 'SELECT'
  )
  AND NOT has_any_column_privilege(
    'service_role', 'public.file_analyses', 'SELECT'
  )
  AND NOT has_table_privilege(
    'service_role', 'public.file_page_analyses', 'SELECT'
  )
  AND NOT has_any_column_privilege(
    'service_role', 'public.file_page_analyses', 'SELECT'
  ),
  'service_role still has no direct AFA SELECT authority'
);

-- ============================================================
-- TRANSACTION-SCOPED FIXTURES
-- ============================================================

INSERT INTO public.branches (id, name, address, is_active)
VALUES (
  '00000000-0000-0000-0000-000000480001',
  'AFA Result Read Branch 048',
  'AFA Result Read Address 048',
  true
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  address = EXCLUDED.address,
  is_active = true;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  ('00000000-0000-0000-0000-000000480011','authenticated','authenticated','afa-result-customer-a-048@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480012','authenticated','authenticated','afa-result-customer-b-048@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480013','authenticated','authenticated','afa-result-branch-admin-048@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480014','authenticated','authenticated','afa-result-super-admin-048@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480015','authenticated','authenticated','afa-result-inactive-048@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000480011','AFA Result Customer A 048','customer',NULL,true),
  ('00000000-0000-0000-0000-000000480012','AFA Result Customer B 048','customer',NULL,true),
  ('00000000-0000-0000-0000-000000480013','AFA Result Branch Admin 048','branch_admin','00000000-0000-0000-0000-000000480001',true),
  ('00000000-0000-0000-0000-000000480014','AFA Result Super Admin 048','super_admin',NULL,true),
  ('00000000-0000-0000-0000-000000480015','AFA Result Inactive 048','customer',NULL,false)
ON CONFLICT (id) DO UPDATE SET
  full_name = EXCLUDED.full_name,
  role = EXCLUDED.role,
  branch_id = EXCLUDED.branch_id,
  is_active = EXCLUDED.is_active;

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  branch_locked_at, configuration_locked_at
)
VALUES
  ('00000000-0000-0000-0000-000000480101','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480102','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480103','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','colored_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480104','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480012','book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480105','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','photo_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480106','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','tarpaulin_printing','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480107','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','book_binding','registered','draft',NULL,NULL),
  ('00000000-0000-0000-0000-000000480108','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','book_binding','registered','draft',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480109','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480110','00000000-0000-0000-0000-000000480001','00000000-0000-0000-0000-000000480011','book_binding','registered','draft',pg_catalog.now(),NULL);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, original_bucket,
  original_object_path, page_count, validation_status
)
VALUES
  ('00000000-0000-0000-0000-000000480201','00000000-0000-0000-0000-000000480101',2,'registered','processing-book-048.pdf','application/pdf','pdf',1000,'order-files','test/048/processing',3,'valid'),
  ('00000000-0000-0000-0000-000000480202','00000000-0000-0000-0000-000000480101',1,'registered','queued-book-048.pdf','application/pdf','pdf',1000,'order-files','test/048/queued',2,'valid'),
  ('00000000-0000-0000-0000-000000480203','00000000-0000-0000-0000-000000480101',4,'registered','failed-book-048.pdf','application/pdf','pdf',1000,'order-files','test/048/failed',5,'valid'),
  ('00000000-0000-0000-0000-000000480204','00000000-0000-0000-0000-000000480101',3,'registered','completed-book-048.pdf','application/pdf','pdf',1000,'order-files','test/048/completed',4,'valid'),
  ('00000000-0000-0000-0000-000000480205','00000000-0000-0000-0000-000000480101',5,'registered','not-analyzed-book-048.pdf','application/pdf','pdf',1000,'order-files','test/048/none',6,'valid'),
  ('00000000-0000-0000-0000-000000480206','00000000-0000-0000-0000-000000480102',1,'registered','bw-pages-048.pdf','application/pdf','pdf',1000,'order-files','test/048/bw',2,'valid'),
  ('00000000-0000-0000-0000-000000480207','00000000-0000-0000-0000-000000480103',1,'registered','colored-page-048.pdf','application/pdf','pdf',1000,'order-files','test/048/colored',1,'valid'),
  ('00000000-0000-0000-0000-000000480208','00000000-0000-0000-0000-000000480109',1,'registered','contradictory-book-page-048.pdf','application/pdf','pdf',1000,'order-files','test/048/book-page',1,'valid'),
  ('00000000-0000-0000-0000-000000480209','00000000-0000-0000-0000-000000480110',1,'registered','contradictory-service-048.pdf','application/pdf','pdf',1000,'order-files','test/048/service',1,'valid');

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  error_code, error_message, started_at, completed_at
)
VALUES
  ('00000000-0000-0000-0000-000000480301','00000000-0000-0000-0000-000000480202','book_binding','queued',NULL,NULL,NULL,NULL,NULL,NULL),
  ('00000000-0000-0000-0000-000000480302','00000000-0000-0000-0000-000000480201','book_binding','processing','book-engine-048',NULL,NULL,NULL,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000480303','00000000-0000-0000-0000-000000480204','book_binding','completed','book-engine-048',4,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480304','00000000-0000-0000-0000-000000480203','book_binding','failed','book-engine-048',NULL,'safe_code','safe internal message',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480305','00000000-0000-0000-0000-000000480206','bw_print','completed','bw-engine-048',2,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480306','00000000-0000-0000-0000-000000480207','colored_print','completed','colored-engine-048',1,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480307','00000000-0000-0000-0000-000000480208','book_binding','completed','book-engine-048',1,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000480308','00000000-0000-0000-0000-000000480209','bw_print','completed','bw-engine-048',1,NULL,NULL,pg_catalog.now(),pg_catalog.now());

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, tier_code_snapshot,
  tier_name_snapshot, has_graphic, black_coverage_pct,
  colored_coverage_pct, analysis_payload
)
VALUES
  ('00000000-0000-0000-0000-000000480305',2,'bw_whole','B&W Whole Page',true,82.50,0.00,'{"processor":"must-not-leak"}'),
  ('00000000-0000-0000-0000-000000480305',1,'bw_minimum','B&W Minimum Text',false,12.25,0.00,'{"processor":"must-not-leak"}'),
  ('00000000-0000-0000-0000-000000480306',1,'colored_whole','Colored Whole Page',true,15.00,67.75,'{"processor":"must-not-leak"}'),
  ('00000000-0000-0000-0000-000000480307',1,'impossible','Impossible Book Page',false,0.00,0.00,'{}'),
  ('00000000-0000-0000-0000-000000480308',1,'impossible','Wrong Service Page',false,0.00,0.00,'{}');

CREATE TEMP TABLE result_read_before_048 AS
SELECT
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(a) ORDER BY a.id) FROM public.file_analyses AS a) AS analyses,
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p) ORDER BY p.id) FROM public.file_page_analyses AS p) AS pages,
  (SELECT pg_catalog.count(*) FROM public.submission_cost_items) AS cost_items,
  (SELECT pg_catalog.count(*) FROM public.orders) AS orders,
  (SELECT pg_catalog.count(*) FROM public.payments) AS payments,
  (SELECT pg_catalog.count(*) FROM public.queue_entries) AS queues,
  (SELECT pg_catalog.count(*) FROM public.order_estimates) AS estimates;

-- ============================================================
-- AUTHORIZATION AND RESPONSE CONTRACT
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000480011","role":"authenticated"}',
  true
);

SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  'an active exact customer can read their mutable Book Binding AFA results'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      )
    ) AS key_record(key)
  ),
  ARRAY['files','service_code','submission_id']::text[],
  'the response contains exactly the approved top-level keys'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      ) -> 'files' -> 0
    ) AS key_record(key)
  ),
  ARRAY['analysis','file_id','file_sequence','original_file_name','validation_status']::text[],
  'each file contains exactly the approved file keys'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      ) -> 'files' -> 0 -> 'analysis'
    ) AS key_record(key)
  ),
  ARRAY['pages','status','total_pages']::text[],
  'each persisted analysis contains exactly the approved analysis keys'
);

SELECT is(
  (
    SELECT pg_catalog.jsonb_agg(file_record.value -> 'file_sequence')
    FROM pg_catalog.jsonb_array_elements(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      ) -> 'files'
    ) AS file_record(value)
  ),
  '[1,2,3,4,5]'::jsonb,
  'multi-file results are deterministically ordered by file_sequence'
);

SELECT is(
  (
    SELECT pg_catalog.jsonb_agg(file_record.value -> 'analysis' -> 'status')
    FROM pg_catalog.jsonb_array_elements(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      ) -> 'files'
    ) AS file_record(value)
  ),
  '["queued","processing","completed","failed",null]'::jsonb,
  'Book Binding queued processing completed failed and no-analysis states project without fabrication'
);

SELECT ok(
  (
    SELECT result_record.result -> 'files' -> 2 -> 'analysis' ->> 'total_pages' = '4'
      AND result_record.result -> 'files' -> 2 -> 'analysis' -> 'pages' = '[]'::jsonb
      AND result_record.result -> 'files' -> 4 -> 'analysis' = 'null'::jsonb
    FROM (
      SELECT public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480101'
      ) AS result
    ) AS result_record
  ),
  'completed Book Binding exposes its trusted total with pages empty and no-analysis remains null'
);

SELECT ok(
  public.get_registered_customer_file_analysis_results(
    '00000000-0000-0000-0000-000000480101'
  )::text !~ 'not_required',
  'a missing analysis is null and never fabricates a not_required AFA status'
);

SELECT is(
  (
    SELECT pg_catalog.jsonb_agg(page_record.value -> 'page_number')
    FROM pg_catalog.jsonb_array_elements(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480102'
      ) -> 'files' -> 0 -> 'analysis' -> 'pages'
    ) AS page_record(value)
  ),
  '[1,2]'::jsonb,
  'persisted B&W page results are ordered by page_number without live reclassification'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480102'
      ) -> 'files' -> 0 -> 'analysis' -> 'pages' -> 0
    ) AS key_record(key)
  ),
  ARRAY[
    'black_coverage_pct','colored_coverage_pct','has_graphic',
    'page_number','tier_code_snapshot','tier_name_snapshot'
  ]::text[],
  'each page contains exactly the approved minimized page keys'
);

SELECT ok(
  (
    SELECT result_record.result -> 'files' -> 0 -> 'analysis' -> 'pages' -> 0 ->> 'tier_code_snapshot' = 'bw_minimum'
      AND result_record.result -> 'files' -> 0 -> 'analysis' -> 'pages' -> 0 ->> 'tier_name_snapshot' = 'B&W Minimum Text'
      AND result_record.result -> 'files' -> 0 -> 'analysis' -> 'pages' -> 1 ->> 'tier_code_snapshot' = 'bw_whole'
    FROM (
      SELECT public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480102'
      ) AS result
    ) AS result_record
  ),
  'B&W projection uses persisted tier snapshots and does not create or recalculate classifications'
);

SELECT ok(
  (
    SELECT result_record.result ->> 'service_code' = 'colored_print'
      AND result_record.result -> 'files' -> 0 -> 'analysis' -> 'pages' -> 0 ->> 'tier_code_snapshot' = 'colored_whole'
      AND (result_record.result -> 'files' -> 0 -> 'analysis' -> 'pages' -> 0 ->> 'colored_coverage_pct')::numeric = 67.75
    FROM (
      SELECT public.get_registered_customer_file_analysis_results(
        '00000000-0000-0000-0000-000000480103'
      ) AS result
    ) AS result_record
  ),
  'Colored projection reads already-persisted classification and coverage values only'
);

SELECT ok(
  NOT (
    public.get_registered_customer_file_analysis_results(
      '00000000-0000-0000-0000-000000480102'
    )::text ~ '"(engine_version|summary|error_code|error_message|original_bucket|original_object_path|preview_bucket|preview_object_path|sha256|customer_id|auth_metadata|coverage_tier_id|analysis_payload|service_role|price|rate_id|cost_item|subtotal|total_amount|payment|queue|estimate|claim_token)"[[:space:]]*:'
  ),
  'the complete customer result contains none of the forbidden internal commercial identity Storage or processor fields'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480104')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'another customer submission is indistinguishable from a nonexistent submission'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000489999')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'a nonexistent submission returns the same non-enumerating result'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results(NULL::uuid)$$,
  '22004',
  'SwiftPress submission identifier must not be NULL',
  'NULL submission identifiers are rejected'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480105')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'Photo Print does not become an AFA workflow or receive fabricated state'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480106')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'Tarpaulin Printing does not become an AFA workflow or receive fabricated state'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480107')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'a branch-unlocked setup is outside the current result-read lifecycle'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480108')$$,
  'P0002',
  'SwiftPress Registered-Customer AFA results are unavailable',
  'a configuration-locked setup is outside the mutable result-read lifecycle'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480109')$$,
  '55000',
  'SwiftPress persisted AFA results are inconsistent',
  'page-level Book Binding classification fails closed instead of being normalized to an empty projection'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480110')$$,
  '55000',
  'SwiftPress persisted AFA results are inconsistent',
  'analysis service conflicting with the submission service fails closed'
);

RESET ROLE;

-- ============================================================
-- NON-CUSTOMER AND INACTIVE CALLERS FAIL CLOSED
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000480013","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  '42501',
  'SwiftPress AFA result read requires an active Registered Customer profile',
  'Branch Admin is rejected as a Registered-Customer caller'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000480014","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  '42501',
  'SwiftPress AFA result read requires an active Registered Customer profile',
  'Super Admin is rejected as a Registered-Customer caller'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000480015","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  '42501',
  'SwiftPress AFA result read requires an active Registered Customer profile',
  'inactive customer is rejected'
);
RESET ROLE;

SELECT pg_catalog.set_config('request.jwt.claims', '{}', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  '42501',
  'SwiftPress AFA result read requires an active Registered Customer profile',
  'an authenticated request without a trusted subject is rejected'
);
RESET ROLE;

SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_file_analysis_results('00000000-0000-0000-0000-000000480101')$$,
  '42501',
  NULL::text,
  'unauthenticated anon execution is denied by the function ACL'
);
RESET ROLE;

-- ============================================================
-- NON-MUTATION AND EXISTING TRUSTED BOUNDARIES
-- ============================================================

SELECT ok(
  (SELECT analyses FROM result_read_before_048) =
    (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(a) ORDER BY a.id) FROM public.file_analyses AS a),
  'result reads change no file_analyses lifecycle or persisted data'
);

SELECT ok(
  (SELECT pages FROM result_read_before_048) =
    (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p) ORDER BY p.id) FROM public.file_page_analyses AS p),
  'result reads create or modify no file_page_analyses rows'
);

SELECT ok(
  (SELECT cost_items FROM result_read_before_048) = (SELECT pg_catalog.count(*) FROM public.submission_cost_items)
  AND (SELECT orders FROM result_read_before_048) = (SELECT pg_catalog.count(*) FROM public.orders)
  AND (SELECT payments FROM result_read_before_048) = (SELECT pg_catalog.count(*) FROM public.payments)
  AND (SELECT queues FROM result_read_before_048) = (SELECT pg_catalog.count(*) FROM public.queue_entries)
  AND (SELECT estimates FROM result_read_before_048) = (SELECT pg_catalog.count(*) FROM public.order_estimates),
  'result reads create no cost items orders payments queues or estimates'
);

SELECT ok(
  pg_catalog.to_regprocedure(
    'public.get_registered_customer_file_analysis_state(uuid)'
  ) IS NOT NULL
  AND has_function_privilege(
    'service_role',
    'public.get_registered_customer_file_analysis_state(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public.get_registered_customer_file_analysis_state(uuid)',
    'EXECUTE'
  ),
  'the existing service-role-only processor recovery reader remains unchanged'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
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
  'queue and all six durable service-role AFA worker RPCs remain executable'
);

SELECT ok(
  (
    SELECT table_record.relrowsecurity
      AND NOT table_record.relforcerowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.file_analyses'::regclass
  )
  AND (
    SELECT table_record.relrowsecurity
      AND NOT table_record.relforcerowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.file_page_analyses'::regclass
  ),
  'AFA RLS remains enabled and not forced'
);

SELECT * FROM finish();

ROLLBACK;
