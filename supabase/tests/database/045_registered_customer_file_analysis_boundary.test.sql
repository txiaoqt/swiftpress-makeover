BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- ROLE, FUNCTION, ACL, AND RLS CONTRACT
-- ============================================================

SELECT ok(
  (
    SELECT count(*) = 1
    FROM pg_catalog.pg_roles AS role_record
    WHERE role_record.rolname = 'swiftpress_file_analysis_owner'
      AND NOT role_record.rolcanlogin
      AND NOT role_record.rolinherit
      AND NOT role_record.rolsuper
      AND NOT role_record.rolcreatedb
      AND NOT role_record.rolcreaterole
      AND NOT role_record.rolreplication
      AND NOT role_record.rolbypassrls
  )
  AND NOT has_schema_privilege(
    'swiftpress_file_analysis_owner', 'public', 'CREATE'
  )
  AND NOT EXISTS (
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
  'analysis owner has every restrictive attribute and no persistent CREATE or unsafe membership'
);

CREATE TEMP TABLE expected_afa_functions (
  function_identity text PRIMARY KEY,
  return_type regtype NOT NULL
) ON COMMIT DROP;

INSERT INTO expected_afa_functions (
  function_identity,
  return_type
)
VALUES
  ('public.queue_registered_customer_file_analysis(uuid)', 'uuid'),
  ('public.claim_registered_customer_file_analysis(uuid,text)', 'jsonb'),
  ('public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)', 'uuid'),
  ('public.fail_registered_customer_file_analysis(uuid,text,text)', 'uuid');

SELECT is(
  (
    SELECT count(*)
    FROM expected_afa_functions AS expected
    WHERE pg_catalog.to_regprocedure(expected.function_identity)
      IS NOT NULL
  ),
  4::bigint,
  'exactly the four approved AFA RPC identities exist'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname IN (
        'queue_registered_customer_file_analysis',
        'claim_registered_customer_file_analysis',
        'complete_registered_customer_file_analysis',
        'fail_registered_customer_file_analysis'
      )
  ),
  4::bigint,
  'the approved AFA RPC names have no additional overloads'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_afa_functions AS expected
    JOIN pg_catalog.pg_proc AS function_record
      ON function_record.oid =
        pg_catalog.to_regprocedure(expected.function_identity)
    WHERE function_record.prorettype = expected.return_type
      AND function_record.provolatile = 'v'
      AND function_record.prosecdef = true
      AND pg_catalog.pg_get_userbyid(
        function_record.proowner
      ) = 'swiftpress_file_analysis_owner'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
  ),
  4::bigint,
  'all four AFA RPCs have the approved return type VOLATILE SECURITY DEFINER owner and search path'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_afa_functions AS expected
    WHERE NOT has_function_privilege(
      'anon', expected.function_identity, 'EXECUTE'
    )
      AND NOT has_function_privilege(
        'authenticated', expected.function_identity, 'EXECUTE'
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
            pg_catalog.to_regprocedure(expected.function_identity)
          AND acl_record.grantee = 0
          AND acl_record.privilege_type = 'EXECUTE'
      )
  ),
  4::bigint,
  'legacy AFA RPCs remain unavailable to browser roles and PUBLIC'
);

SELECT ok(
  has_function_privilege('service_role','public.queue_registered_customer_file_analysis(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.claim_registered_customer_file_analysis(uuid,text)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.fail_registered_customer_file_analysis(uuid,text,text)','EXECUTE'),
  'Package 3 keeps durable queue admission and closes ownerless legacy execution RPCs'
);

SELECT ok(
  NOT has_table_privilege(
    'service_role', 'public.file_analyses', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'service_role', 'public.file_page_analyses', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.file_analyses', 'status', 'UPDATE'
  )
  AND NOT has_column_privilege(
    'service_role', 'public.file_page_analyses', 'page_number', 'INSERT'
  ),
  'service_role receives no direct AFA table mutation authority'
);

SET LOCAL ROLE service_role;

SELECT throws_ok(
  $$
    INSERT INTO public.file_analyses (
      id,
      file_id,
      service_code
    )
    VALUES (
      '00000000-0000-0000-0000-000000459999',
      '00000000-0000-0000-0000-000000459998',
      'bw_print'
    )
  $$,
  '42501',
  NULL::text,
  'service_role direct file-analysis insertion is denied'
);

RESET ROLE;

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
    WHERE table_record.oid =
      'public.file_page_analyses'::regclass
  ),
  'RLS is enabled but not forced on both AFA tables'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid IN (
      'public.file_analyses'::regclass,
      'public.file_page_analyses'::regclass
    )
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_analysis_owner'::regrole::oid
      ]::oid[]
      AND policy_record.polname IN (
        'file_analyses_file_analysis_owner_select',
        'file_analyses_file_analysis_owner_insert',
        'file_analyses_file_analysis_owner_update',
        'file_page_analyses_file_analysis_owner_select',
        'file_page_analyses_file_analysis_owner_insert'
      )
  ),
  5::bigint,
  'the five AFA-table policies target only the dedicated analysis owner'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polname IN (
      'order_submissions_file_analysis_owner_select',
      'order_files_file_analysis_owner_select'
    )
      AND policy_record.polroles = ARRAY[
        'swiftpress_file_analysis_owner'::regrole::oid
      ]::oid[]
  ),
  2::bigint,
  'the two dependency-table SELECT policies target only the analysis owner'
);

SELECT ok(
  (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.order_submissions'::regclass
  )
  AND (
    SELECT table_record.relrowsecurity
    FROM pg_catalog.pg_class AS table_record
    WHERE table_record.oid = 'public.order_files'::regclass
  )
  AND (
    SELECT count(*) = 10
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polname IN (
      'order_submissions_registered_customer_select_own',
      'order_submissions_protected_owner_insert_registered',
      'order_submissions_protected_owner_select_registered_customer',
      'order_submissions_protected_owner_update_pre_upload_branch',
      'order_submissions_protected_owner_update_first_file_branch_lock',
      'order_files_protected_owner_insert_registered_pending',
      'order_files_protected_owner_select_registered_setup',
      'order_submissions_file_validation_owner_select',
      'order_files_file_validation_owner_select',
      'order_files_file_validation_owner_update'
    )
  ),
  'existing order_submissions and order_files RLS and established SELECT/INSERT/UPDATE policies remain intact'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated', 'public.file_analyses', 'SELECT, INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'anon', 'public.file_page_analyses', 'SELECT, INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'authenticated', 'public.order_files', 'SELECT'
  )
  AND NOT has_table_privilege(
    'anon', 'public.order_submissions', 'SELECT'
  ),
  'Migration 37 browser-facing base-table lockdown remains intact'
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
    WHERE role_record.rolname = 'swiftpress_file_validation_owner'
  )
  AND NOT has_schema_privilege(
    'swiftpress_file_validation_owner', 'public', 'CREATE'
  )
  AND pg_catalog.pg_get_userbyid(
    (
      SELECT function_record.proowner
      FROM pg_catalog.pg_proc AS function_record
      WHERE function_record.oid =
        'public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)'::regprocedure
    )
  ) = 'swiftpress_file_validation_owner',
  'the dedicated validation owner and its protected completion ownership remain unchanged'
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
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.file_analyses', 'INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_function_owner',
    'public.file_page_analyses', 'INSERT, UPDATE, DELETE'
  ),
  'shared protected-function owner remains restricted and receives no AFA mutation authority'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_file_analysis_owner',
    'public.file_analyses', 'status', 'UPDATE'
  )
  AND has_column_privilege(
    'swiftpress_file_analysis_owner',
    'public.file_page_analyses', 'page_number', 'INSERT'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.file_analyses', 'UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.file_page_analyses', 'UPDATE'
  )
  AND has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.file_page_analyses', 'DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.submission_cost_items', 'SELECT, INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.payments', 'SELECT, INSERT, UPDATE, DELETE'
  )
  AND NOT has_table_privilege(
    'swiftpress_file_analysis_owner',
    'public.queue_entries', 'SELECT, INSERT, UPDATE, DELETE'
  ),
  'analysis owner has cumulative atomic page-replacement authority and no pricing payment or queue authority'
);

-- ============================================================
-- TRANSACTION-SCOPED CONFLICT-SAFE PREREQUISITES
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
  ('bw_print','B&W Print',true,true,true,true,30,104857600,ARRAY['pdf','docx'],ARRAY['application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document'],'standard','queue_based'),
  ('colored_print','Colored Print',true,true,true,true,30,104857600,ARRAY['pdf','docx'],ARRAY['application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document'],'standard','queue_based'),
  ('book_binding','Book Binding',true,true,true,true,30,104857600,ARRAY['pdf','docx'],ARRAY['application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document'],'standard','queue_based'),
  ('photo_print','Photo Print',true,true,true,false,30,104857600,ARRAY['jpg','jpeg','png'],ARRAY['image/jpeg','image/png'],'standard','queue_based'),
  ('tarpaulin_printing','Tarpaulin Printing',true,true,false,false,1,104857600,ARRAY['pdf','docx','png','jpg','jpeg'],ARRAY['application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document','image/png','image/jpeg'],'tarpaulin','production_window')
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

INSERT INTO public.coverage_tiers (
  service_code,
  tier_code,
  display_name,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct,
  sort_order,
  is_active
)
VALUES
  ('bw_print','afa_bw_low_045','AFA B&W Low 045','minimum_text',NULL,NULL,1,true),
  ('bw_print','afa_bw_high_045','AFA B&W High 045','graphic_presence',NULL,NULL,2,true),
  ('bw_print','afa_bw_inactive_045','AFA B&W Inactive 045','graphic_presence',NULL,NULL,3,false),
  ('colored_print','afa_color_low_045','AFA Color Low 045','minimum_text',NULL,NULL,1,true)
ON CONFLICT (service_code, tier_code)
DO UPDATE SET
  display_name = EXCLUDED.display_name,
  trigger_type = EXCLUDED.trigger_type,
  minimum_coverage_pct = EXCLUDED.minimum_coverage_pct,
  maximum_coverage_pct = EXCLUDED.maximum_coverage_pct,
  sort_order = EXCLUDED.sort_order,
  is_active = EXCLUDED.is_active;

INSERT INTO public.branches (
  id,
  name,
  address,
  is_active
)
VALUES (
  '00000000-0000-0000-0000-000000450001',
  'File Analysis Branch 045',
  'File Analysis Address 045',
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
) WHERE id='00000000-0000-0000-0000-000000450001';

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
  '00000000-0000-0000-0000-000000450002',
  'authenticated',
  'authenticated',
  'file-analysis-customer-045@example.invalid',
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
  '00000000-0000-0000-0000-000000450002',
  'File Analysis Customer 045',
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
  '00000000-0000-0000-0000-000000450003',
  '00000000-0000-0000-0000-000000450001',
  'file-analysis-guest-token-hash-045'
)
ON CONFLICT (id) DO NOTHING;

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
  ('00000000-0000-0000-0000-000000450101','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450102','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'colored_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450103','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'book_binding','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450104','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'photo_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450105','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'tarpaulin_printing','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450106','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450107','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450108','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450109','00000000-0000-0000-0000-000000450001',NULL,'00000000-0000-0000-0000-000000450003','bw_print','walk_in','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450110','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450111','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450112','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450113','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450114','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000450115','00000000-0000-0000-0000-000000450001','00000000-0000-0000-0000-000000450002',NULL,'bw_print','registered','draft',pg_catalog.now(),NULL);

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
  preview_bucket,
  preview_object_path,
  page_count,
  validation_status,
  deleted_at,
  deletion_reason
)
VALUES
  ('00000000-0000-0000-0000-000000450201','00000000-0000-0000-0000-000000450101',1,'registered','bw-045.pdf','application/pdf','pdf',1000,'order-files','test/045/bw',NULL,NULL,2,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450202','00000000-0000-0000-0000-000000450102',1,'registered','color-045.docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document','docx',1000,'order-files','test/045/color','order-files','test/045/color-preview',2,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450203','00000000-0000-0000-0000-000000450103',1,'registered','book-045.pdf','application/pdf','pdf',1000,'order-files','test/045/book',NULL,NULL,3,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450204','00000000-0000-0000-0000-000000450104',1,'registered','photo-045.jpg','image/jpeg','jpg',1000,'order-files','test/045/photo',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450205','00000000-0000-0000-0000-000000450105',1,'registered','tarp-045.pdf','application/pdf','pdf',1000,'order-files','test/045/tarp',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450206','00000000-0000-0000-0000-000000450106',1,'registered','pending-045.pdf','application/pdf','pdf',1000,'order-files','test/045/pending',NULL,NULL,NULL,'pending',NULL,NULL),
  ('00000000-0000-0000-0000-000000450207','00000000-0000-0000-0000-000000450107',1,'registered','invalid-045.pdf','application/pdf','pdf',1000,'order-files','test/045/invalid',NULL,NULL,1,'invalid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450208','00000000-0000-0000-0000-000000450108',1,'registered','deleted-045.pdf','application/pdf','pdf',1000,NULL,NULL,NULL,NULL,1,'valid',pg_catalog.now(),'test deletion 045'),
  ('00000000-0000-0000-0000-000000450209','00000000-0000-0000-0000-000000450109',1,'walk_in_temporary','walk-in-045.pdf','application/pdf','pdf',1000,'order-files','test/045/walk-in',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450210','00000000-0000-0000-0000-000000450110',1,'registered','ordered-045.pdf','application/pdf','pdf',1000,'order-files','test/045/ordered',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450211','00000000-0000-0000-0000-000000450111',1,'registered','non-draft-045.pdf','application/pdf','pdf',1000,'order-files','test/045/non-draft',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450212','00000000-0000-0000-0000-000000450112',1,'registered','no-lock-045.pdf','application/pdf','pdf',1000,'order-files','test/045/no-lock',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450213','00000000-0000-0000-0000-000000450113',1,'registered','config-lock-045.pdf','application/pdf','pdf',1000,'order-files','test/045/config-lock',NULL,NULL,1,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450214','00000000-0000-0000-0000-000000450114',1,'registered','validation-045.pdf','application/pdf','pdf',1000,'order-files','test/045/validation',NULL,NULL,2,'valid',NULL,NULL),
  ('00000000-0000-0000-0000-000000450215','00000000-0000-0000-0000-000000450115',1,'registered','failure-045.pdf','application/pdf','pdf',1000,'order-files','test/045/failure',NULL,NULL,1,'valid',NULL,NULL);

UPDATE public.order_submissions
SET status = 'processing'
WHERE id = '00000000-0000-0000-0000-000000450111';

UPDATE public.order_submissions
SET branch_locked_at = NULL
WHERE id = '00000000-0000-0000-0000-000000450112';

UPDATE public.order_submissions
SET configuration_locked_at = pg_catalog.now()
WHERE id = '00000000-0000-0000-0000-000000450113';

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
  total_pages,
  total_amount,
  customer_display_name_snapshot,
  service_display_name_snapshot,
  confirmed_at
)
VALUES (
  '00000000-0000-0000-0000-000000450301',
  'ORDER-AFA-045',
  '00000000-0000-0000-0000-000000450110',
  '00000000-0000-0000-0000-000000450001',
  '00000000-0000-0000-0000-000000450002',
  'bw_print',
  'registered',
  'confirmed',
  'standard',
  1,
  1.00,
  'File Analysis Customer 045',
  'B&W Print',
  pg_catalog.now()
);

UPDATE public.order_files
SET order_id = '00000000-0000-0000-0000-000000450301'
WHERE id = '00000000-0000-0000-0000-000000450210';

CREATE TEMP TABLE afa_side_effect_baseline AS
SELECT
  (SELECT count(*) FROM public.submission_cost_items) AS cost_count,
  (SELECT count(*) FROM public.payments) AS payment_count,
  (SELECT count(*) FROM public.orders) AS order_count,
  (SELECT count(*) FROM public.queue_entries) AS queue_count;

CREATE TEMP TABLE afa_ids (
  label text PRIMARY KEY,
  analysis_id uuid NOT NULL
) ON COMMIT DROP;

-- ============================================================
-- QUEUE ELIGIBILITY AND IDEMPOTENCY
-- ============================================================

INSERT INTO afa_ids VALUES
  ('bw', public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450201')),
  ('colored', public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450202')),
  ('book', public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450203')),
  ('validation', public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450214')),
  ('failure', public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450215'));

UPDATE public.file_analyses AS analysis_record
SET created_at = timestamp with time zone '2000-01-01 00:00:00+00'
  + CASE id_record.label
      WHEN 'bw' THEN interval '0 seconds'
      WHEN 'colored' THEN interval '1 second'
      WHEN 'validation' THEN interval '2 seconds'
      WHEN 'failure' THEN interval '3 seconds'
      ELSE interval '4 seconds'
    END
FROM afa_ids AS id_record
WHERE analysis_record.id = id_record.analysis_id;

SELECT is(
  (
    SELECT count(*)
    FROM public.file_analyses
    WHERE file_id IN (
      '00000000-0000-0000-0000-000000450201',
      '00000000-0000-0000-0000-000000450202',
      '00000000-0000-0000-0000-000000450203'
    )
      AND status = 'queued'
      AND service_code IN ('bw_print','colored_print','book_binding')
  ),
  3::bigint,
  'valid B&W Colored and Book Binding files queue with derived service codes'
);

SELECT is(
  public.queue_registered_customer_file_analysis(
    '00000000-0000-0000-0000-000000450201'
  ),
  (SELECT analysis_id FROM afa_ids WHERE label = 'bw'),
  'compatible repeated queue returns the existing analysis identifier'
);

SELECT throws_ok(
  $$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450204')$$,
  'P0002', NULL::text, 'Photo Print is rejected by AFA queueing'
);

SELECT is(
  (SELECT count(*) FROM public.file_analyses WHERE file_id = '00000000-0000-0000-0000-000000450204'),
  0::bigint,
  'Photo Print rejection creates no AFA row'
);

SELECT throws_ok(
  $$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450205')$$,
  'P0002', NULL::text, 'Tarpaulin Printing is rejected by AFA queueing'
);

SELECT is(
  (SELECT count(*) FROM public.file_analyses WHERE file_id = '00000000-0000-0000-0000-000000450205'),
  0::bigint,
  'Tarpaulin rejection creates no AFA row'
);

SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450206')$$,'P0002',NULL::text,'pending validation is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450207')$$,'P0002',NULL::text,'invalid validation is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450208')$$,'P0002',NULL::text,'deleted file is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450209')$$,'P0002',NULL::text,'walk-in file is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450210')$$,'P0002',NULL::text,'order-linked file is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450211')$$,'P0002',NULL::text,'non-draft submission is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450212')$$,'P0002',NULL::text,'missing branch lock is rejected');
SELECT throws_ok($$SELECT public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000450213')$$,'P0002',NULL::text,'configuration-locked submission is rejected');

-- ============================================================
-- CLAIM AND ENGINE-VERSION CONTRACT
-- ============================================================

SELECT is(
  public.claim_next_registered_customer_file_analysis(
    'afa-worker-bw-045','afa-engine-045','document',120,3
  ) ->> 'service_code',
  'bw_print',
  'queued B&W analysis transitions to processing and returns its trusted service'
);

SELECT ok(
  (
    SELECT status = 'processing'
      AND engine_version = 'afa-engine-045'
      AND started_at IS NOT NULL
    FROM public.file_analyses
    WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'bw')
  ),
  'claim stores the engine version and database-controlled start timestamp'
);

SELECT is(
  public.renew_registered_customer_file_analysis_lease(
    (SELECT analysis_id FROM afa_ids WHERE label = 'bw'),
    'afa-worker-bw-045',120
  ),
  true,
  'the owning worker can renew its processing lease'
);

SELECT ok(
  NOT public.renew_registered_customer_file_analysis_lease(
    (SELECT analysis_id FROM afa_ids WHERE label = 'bw'),
    'conflicting-worker-045',120
  ),
  'a conflicting worker cannot renew another worker lease'
);

SELECT throws_ok(
  $$SELECT public.claim_next_registered_customer_file_analysis('afa-worker-invalid-045','   ','document',120,3)$$,
  '22023',
  NULL::text,
  'blank engine version is rejected'
);

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-worker-colored-045','afa-engine-045','document',120,3
);

SELECT ok(
  (
    SELECT
      context_record.context ?& ARRAY[
        'analysis_id','file_id','submission_id','service_code',
        'extension','mime_type','page_count','original_bucket',
        'original_object_path','preview_bucket',
        'preview_object_path','engine_version','coverage_tiers'
      ]
      AND NOT context_record.context ?| ARRAY[
        'customer_id','email','payment','total_amount','price',
        'signed_url','auth_metadata'
      ]
      AND pg_catalog.jsonb_array_length(
        context_record.context -> 'coverage_tiers'
      ) >= 2
    FROM (
      SELECT public.claim_next_registered_customer_file_analysis(
        'afa-worker-validation-045','afa-engine-045','document',120,3
      ) AS context
    ) AS context_record
  ),
  'claim returns minimized trusted context and current active B&W coverage configuration without PII or pricing'
);

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-worker-book-045','afa-engine-045','book_binding',120,3
);

SELECT public.claim_next_registered_customer_file_analysis(
  'afa-worker-failure-045','afa-engine-045','document',120,3
);

-- ============================================================
-- COMPLETION VALIDATION AND ATOMIC PAGE PERSISTENCE
-- ============================================================

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',1,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"bad-total"}',
    '[]'
  ),
  '22023', NULL::text,
  'completion reconciles caller total pages with trusted validated page count'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"duplicate"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id),
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id)
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_low_045'
    )
  ),
  '22023', NULL::text, 'duplicate page results are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"missing"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id)
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_low_045'
    )
  ),
  '22023', NULL::text, 'missing page results are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"extra"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id),
        pg_catalog.jsonb_build_object('page_number',2,'coverage_tier_id',tier.id),
        pg_catalog.jsonb_build_object('page_number',3,'coverage_tier_id',tier.id)
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_low_045'
    )
  ),
  '22023', NULL::text, 'extra page results are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"cross-service"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id),
        pg_catalog.jsonb_build_object('page_number',2,'coverage_tier_id',tier.id)
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'colored_print'
        AND tier.tier_code = 'afa_color_low_045'
    )
  ),
  '22023', NULL::text, 'cross-service coverage tiers are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"inactive"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object('page_number',1,'coverage_tier_id',tier.id),
        pg_catalog.jsonb_build_object('page_number',2,'coverage_tier_id',tier.id)
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_inactive_045'
    )
  ),
  '22023', NULL::text, 'inactive coverage tiers are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '{"kind":"caller-snapshot"}',
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'page_number',1,
          'coverage_tier_id',tier.id,
          'tier_code_snapshot','caller-controlled'
        ),
        pg_catalog.jsonb_build_object(
          'page_number',2,
          'coverage_tier_id',tier.id
        )
      )::text
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_low_045'
    )
  ),
  '22023', NULL::text,
  'caller-authored tier snapshots are rejected'
);

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-validation-045'',2,%L::jsonb,%L::jsonb)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'validation'),
    '["not-an-object"]',
    '[]'
  ),
  '22023', NULL::text,
  'file-level completion summary must be a JSON object'
);

SELECT is(
  public.complete_registered_customer_file_analysis_attempt(
    (SELECT analysis_id FROM afa_ids WHERE label = 'bw'),
    'afa-worker-bw-045',
    2,
    '{"kind":"bw-complete"}'::jsonb,
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'page_number',1,'coverage_tier_id',tier.id,
          'has_graphic',false,'black_coverage_pct',10.25,
          'analysis_payload',pg_catalog.jsonb_build_object('source','afa-045')
        ),
        pg_catalog.jsonb_build_object(
          'page_number',2,'coverage_tier_id',tier.id,
          'has_graphic',true,'black_coverage_pct',20.50
        )
      )
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'bw_print'
        AND tier.tier_code = 'afa_bw_low_045'
    )
  ),
  (SELECT analysis_id FROM afa_ids WHERE label = 'bw'),
  'B&W analysis completes atomically with an exact page set'
);

SELECT ok(
  (
    SELECT count(*) = 2
      AND min(page_number) = 1
      AND max(page_number) = 2
      AND bool_and(tier_code_snapshot = 'afa_bw_low_045')
      AND bool_and(tier_name_snapshot = 'AFA B&W Low 045')
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      (SELECT analysis_id FROM afa_ids WHERE label = 'bw')
  ),
  'B&W page persistence derives trusted database tier snapshots'
);

SELECT is(
  public.complete_registered_customer_file_analysis_attempt(
    (SELECT analysis_id FROM afa_ids WHERE label = 'colored'),
    'afa-worker-colored-045',
    2,
    '{"kind":"colored-complete","algorithm_version":"colored-printable-color-v5"}'::jsonb,
    (
      SELECT pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'page_number',1,'coverage_tier_id',tier.id,
          'colored_coverage_pct',25.00,'colored_pricing_coverage_pct',25.00,
          'analysis_payload',pg_catalog.jsonb_build_object(
            'algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR',
            'pricing_family','colored','commercial_coverage_pct',25,
            'colored_coverage_pct',25,'colored_pricing_coverage_pct',25,'color_detection_state','DETECTED',
            'is_blank',false,'visual_surcharge_tier',NULL,'logo_state','NOT_DETECTED','visual_only',false
          )
        ),
        pg_catalog.jsonb_build_object(
          'page_number',2,'coverage_tier_id',tier.id,
          'colored_coverage_pct',75.00,'colored_pricing_coverage_pct',75.00,
          'analysis_payload',pg_catalog.jsonb_build_object(
            'algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR',
            'pricing_family','colored','commercial_coverage_pct',75,
            'colored_coverage_pct',75,'colored_pricing_coverage_pct',75,'color_detection_state','DETECTED',
            'is_blank',false,'visual_surcharge_tier',NULL,'logo_state','NOT_DETECTED','visual_only',false
          )
        )
      )
      FROM public.coverage_tiers AS tier
      WHERE tier.service_code = 'colored_print'
        AND tier.tier_code = 'afa_color_low_045'
    )
  ),
  (SELECT analysis_id FROM afa_ids WHERE label = 'colored'),
  'Colored analysis completes with exactly pages one through N'
);

SELECT is(
  public.complete_registered_customer_file_analysis_attempt(
    (SELECT analysis_id FROM afa_ids WHERE label = 'book'),
    'afa-worker-book-045',
    3,
    '{"kind":"book-complete"}'::jsonb,
    '[]'::jsonb
  ),
  (SELECT analysis_id FROM afa_ids WHERE label = 'book'),
  'Book Binding completes with trusted total pages and an empty page-result array'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      (SELECT analysis_id FROM afa_ids WHERE label = 'book')
  ),
  0::bigint,
  'Book Binding completion fabricates no page classifications'
);

SELECT ok(
  (
    SELECT status = 'completed'
      AND total_pages = 2
      AND summary = '{"kind":"bw-complete"}'::jsonb
      AND completed_at IS NOT NULL
    FROM public.file_analyses
    WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'bw')
  ),
  'file-level completion stores trusted totals summary and database-controlled timestamp'
);

SELECT ok(
  (SELECT status = 'completed' AND worker_id IS NULL AND lease_expires_at IS NULL
   FROM public.file_analyses WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'bw')),
  'completed work is terminal and releases worker ownership'
);

SELECT ok(
  public.queue_registered_customer_file_analysis(
    '00000000-0000-0000-0000-000000450201'
  ) = (SELECT analysis_id FROM afa_ids WHERE label = 'bw')
  AND (
    SELECT status = 'completed'
    FROM public.file_analyses
    WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'bw')
  ),
  'repeated queue returns completed work without resetting it'
);

-- ============================================================
-- PROCESSING FAILURE AND SIDE-EFFECT ISOLATION
-- ============================================================

SELECT throws_ok(
  pg_catalog.format(
    'SELECT public.fail_registered_customer_file_analysis_attempt(%L::uuid,''afa-worker-failure-045'',%L,%L)',
    (SELECT analysis_id FROM afa_ids WHERE label = 'failure'),
    '   ',
    '   '
  ),
  '22023', NULL::text,
  'failure requires at least one safe nonblank error field'
);

SELECT is(
  public.fail_registered_customer_file_analysis_attempt(
    (SELECT analysis_id FROM afa_ids WHERE label = 'failure'),
    'afa-worker-failure-045',
    '  analyzer_unreadable  ',
    '  The analyzer could not interpret this document.  '
  ),
  (SELECT analysis_id FROM afa_ids WHERE label = 'failure'),
  'processing analysis transitions to failed'
);

SELECT ok(
  (
    SELECT status = 'failed'
      AND error_code = 'analyzer_unreadable'
      AND error_message =
        'The analyzer could not interpret this document.'
      AND completed_at IS NOT NULL
    FROM public.file_analyses
    WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'failure')
  ),
  'failure stores bounded trimmed safe information and a database timestamp'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.file_page_analyses
    WHERE file_analysis_id =
      (SELECT analysis_id FROM afa_ids WHERE label = 'failure')
  ),
  0::bigint,
  'failure creates no page-classification rows'
);

SELECT ok(
  (SELECT status = 'failed' AND worker_id IS NULL AND lease_expires_at IS NULL
   FROM public.file_analyses WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'failure')),
  'failed work is terminal and releases worker ownership'
);

SELECT ok(
  public.queue_registered_customer_file_analysis(
    '00000000-0000-0000-0000-000000450215'
  ) = (SELECT analysis_id FROM afa_ids WHERE label = 'failure')
  AND (
    SELECT status = 'failed'
    FROM public.file_analyses
    WHERE id = (SELECT analysis_id FROM afa_ids WHERE label = 'failure')
  ),
  'repeated queue returns failed work without resetting it'
);

SELECT ok(
  (
    SELECT
      baseline.cost_count =
        (SELECT count(*) FROM public.submission_cost_items)
      AND baseline.payment_count =
        (SELECT count(*) FROM public.payments)
      AND baseline.order_count =
        (SELECT count(*) FROM public.orders)
      AND baseline.queue_count =
        (SELECT count(*) FROM public.queue_entries)
    FROM afa_side_effect_baseline AS baseline
  ),
  'AFA causes no pricing order payment or queue side effects'
);

SELECT * FROM finish();

ROLLBACK;
