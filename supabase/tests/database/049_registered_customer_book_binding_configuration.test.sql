BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- ROLE, FUNCTION, ACL, RLS, AND LEAST-PRIVILEGE CONTRACT
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles AS role_record
    WHERE role_record.rolname =
        'swiftpress_customer_configuration_owner'
      AND NOT role_record.rolcanlogin
      AND NOT role_record.rolinherit
      AND NOT role_record.rolsuper
      AND NOT role_record.rolcreatedb
      AND NOT role_record.rolcreaterole
      AND NOT role_record.rolreplication
      AND NOT role_record.rolbypassrls
  ),
  'the dedicated configuration owner exists with every restrictive role attribute'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_customer_configuration_owner',
    'public',
    'CREATE'
  ),
  'the dedicated configuration owner retains no public-schema CREATE authority'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_customer_configuration_owner'::regrole
      OR membership_record.member =
        'swiftpress_customer_configuration_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  'the dedicated configuration owner retains no unsafe inheritable or settable membership'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_customer_configuration_owner'::regrole
      AND membership_record.member IN (
        'anon'::regrole,
        'authenticated'::regrole,
        'service_role'::regrole
      )
    )
    OR (
      membership_record.member =
        'swiftpress_customer_configuration_owner'::regrole
      AND membership_record.roleid IN (
        'anon'::regrole,
        'authenticated'::regrole,
        'service_role'::regrole
      )
    )
  ),
  'the dedicated owner has no browser-role or service-role membership in either direction'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      ('public.get_registered_customer_book_binding_configuration(uuid)'),
      ('public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)')
    ) AS expected(function_identity)
    WHERE pg_catalog.to_regprocedure(expected.function_identity)
      IS NOT NULL
  ),
  2::bigint,
  'the exact two approved Book Binding configuration function identities exist'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = function_record.pronamespace
    WHERE namespace_record.nspname = 'public'
      AND function_record.proname IN (
        'get_registered_customer_book_binding_configuration',
        'set_registered_customer_book_binding_configuration'
      )
  ),
  2::bigint,
  'the approved configuration function names have no unintended overloads'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND function_record.prorettype = 'jsonb'::regtype
  ),
  2::bigint,
  'both configuration functions return jsonb'
);

SELECT is(
  (
    SELECT function_record.provolatile::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure
  ),
  's'::text,
  'the configuration getter is STABLE'
);

SELECT is(
  (
    SELECT function_record.provolatile::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
  ),
  'v'::text,
  'the configuration setter is VOLATILE'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND function_record.prosecdef
  ),
  2::bigint,
  'both configuration functions are SECURITY DEFINER'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_customer_configuration_owner'
  ),
  2::bigint,
  'both configuration functions are owned by the dedicated configuration owner'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
  ),
  2::bigint,
  'both configuration functions use only pg_catalog as search_path'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      ('public.get_registered_customer_book_binding_configuration(uuid)'),
      ('public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)')
    ) AS expected(function_identity)
    WHERE has_function_privilege(
      'authenticated', expected.function_identity, 'EXECUTE'
    )
  ),
  2::bigint,
  'authenticated may execute both configuration functions'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  0::bigint,
  'PUBLIC may execute neither configuration function'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      ('public.get_registered_customer_book_binding_configuration(uuid)'),
      ('public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)')
    ) AS expected(function_identity)
    WHERE has_function_privilege(
      'anon', expected.function_identity, 'EXECUTE'
    )
  ),
  0::bigint,
  'anon may execute neither configuration function'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      ('public.get_registered_customer_book_binding_configuration(uuid)'),
      ('public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)')
    ) AS expected(function_identity)
    WHERE has_function_privilege(
      'service_role', expected.function_identity, 'EXECUTE'
    )
  ),
  0::bigint,
  'service_role may execute neither configuration function'
);

CREATE TEMP TABLE application_tables_049 (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO application_tables_049 (table_name)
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
    FROM application_tables_049 AS table_record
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
  'browser-facing PUBLIC anon and authenticated base-table lockdown remains intact'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'SELECT'
  ),
  'the dedicated owner has no broad table-level order_submissions SELECT'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'UPDATE'
  ),
  'the dedicated owner has no broad table-level order_submissions UPDATE'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(
      column_privilege.column_name::text
      ORDER BY column_privilege.column_name
    )
    FROM information_schema.column_privileges AS column_privilege
    WHERE column_privilege.table_schema = 'public'
      AND column_privilege.table_name = 'order_submissions'
      AND column_privilege.grantee =
        'swiftpress_customer_configuration_owner'
      AND column_privilege.privilege_type = 'UPDATE'
  ),
  ARRAY[
    'book_name_count',
    'book_title_line_count',
    'colored_paper_stock',
    'paper_size',
    'quantity'
  ]::text[],
  'the dedicated owner has UPDATE only on the five cumulative approved configuration columns'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'branch_id',
    'UPDATE'
  ),
  'the dedicated owner cannot update branch_id'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'branch_locked_at',
    'UPDATE'
  ),
  'the dedicated owner cannot update branch_locked_at'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'configuration_locked_at',
    'UPDATE'
  ),
  'the dedicated owner cannot update configuration_locked_at'
);

SELECT ok(
  NOT has_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.order_submissions',
    'total_pages',
    'UPDATE'
  ),
  'the dedicated owner cannot update total_pages'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM (VALUES
      ('branch_id'), ('customer_id'), ('guest_session_id'),
      ('service_code'), ('order_type'), ('status'), ('total_pages'),
      ('subtotal_amount'), ('finishing_amount'), ('addon_amount'),
      ('total_amount'), ('calculation_snapshot'),
      ('uses_provisional_configuration'), ('branch_locked_at'),
      ('configuration_locked_at'), ('expires_at')
    ) AS forbidden(column_name)
    WHERE has_column_privilege(
      'swiftpress_customer_configuration_owner',
      'public.order_submissions',
      forbidden.column_name,
      'UPDATE'
    )
  ),
  0::bigint,
  'the dedicated owner has no money snapshot lifecycle ownership service or lock-column UPDATE authority'
);

SELECT ok(
  has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_id',
    'UPDATE'
  )
  AND has_column_privilege(
    'swiftpress_function_owner',
    'public.order_submissions',
    'branch_locked_at',
    'UPDATE'
  )
  AND EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_update_pre_upload_branch'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  )
  AND EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'public.order_submissions'::regclass
      AND policy_record.polname =
        'order_submissions_protected_owner_update_first_file_branch_lock'
      AND policy_record.polroles = ARRAY[
        'swiftpress_function_owner'::regrole::oid
      ]::oid[]
  ),
  'existing swiftpress_function_owner branch grants and policies remain intact'
);

SELECT is(
  (
    SELECT pg_catalog.count(*)
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polrelid =
        'public.order_submissions'::regclass
      AND policy_record.polname IN (
        'order_submissions_customer_configuration_owner_select',
        'order_submissions_customer_configuration_owner_update'
      )
      AND policy_record.polroles = ARRAY[
        'swiftpress_customer_configuration_owner'::regrole::oid
      ]::oid[]
  ),
  2::bigint,
  'the two new configuration policies target only the dedicated configuration owner'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_analyses',
    'INSERT, UPDATE, DELETE'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_analyses',
    'INSERT, UPDATE'
  )
  AND NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_page_analyses',
    'INSERT, UPDATE, DELETE'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_page_analyses',
    'INSERT, UPDATE'
  ),
  'the dedicated configuration owner has no direct AFA mutation authority'
);

SELECT ok(
  NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_analyses',
    'SELECT'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_analyses',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_page_analyses',
    'SELECT'
  )
  AND NOT has_any_column_privilege(
    'swiftpress_customer_configuration_owner',
    'public.file_page_analyses',
    'SELECT'
  ),
  'the dedicated owner reuses the protected AFA projection without direct AFA reads'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_customer_configuration_owner',
    'public.get_registered_customer_file_analysis_results(uuid)',
    'EXECUTE'
  )
  AND (
    SELECT pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_function_owner'
      AND function_record.prosecdef
      AND function_record.provolatile = 's'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.get_registered_customer_file_analysis_results(uuid)'::regprocedure
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.get_registered_customer_file_analysis_results(uuid)',
    'EXECUTE'
  ),
  'safe minimized AFA result reuse remains SECURITY DEFINER and unavailable to service_role'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_customer_configuration_owner',
    'public.current_profile_id()',
    'EXECUTE'
  )
  AND has_function_privilege(
    'swiftpress_customer_configuration_owner',
    'public.current_user_role()',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'swiftpress_customer_configuration_owner',
    'public.current_branch_id()',
    'EXECUTE'
  ),
  'the dedicated owner receives only the two required authorization-helper executions'
);

SELECT ok(
  (
    SELECT pg_catalog.pg_get_functiondef(function_record.oid) ~
      'FOR UPDATE'
      AND pg_catalog.pg_get_functiondef(function_record.oid) ~
        'configuration_locked_at IS NULL'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
  ),
  'the setter row-locks the authoritative submission and retains a final lifecycle guard'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(enum_record.enumlabel::text ORDER BY enum_record.enumsortorder)
    FROM pg_catalog.pg_enum AS enum_record
    WHERE enum_record.enumtypid = 'public.paper_size'::regtype
  ),
  ARRAY['short','long','a4','a5']::text[],
  'paper_size contains the cumulative global labels including service-gated A5'
);

SELECT ok(
  (
    SELECT pg_catalog.pg_get_functiondef(function_record.oid)
      !~* 'binding_type|submission_cost_items|payments|orders|queue_entries|order_estimates'
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      'public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
  ),
  'the setter has no binding type pricing payment order queue or estimate dependency'
);

-- ============================================================
-- TRANSACTION-SCOPED FIXTURES
-- ============================================================

INSERT INTO public.branches (id, name, address, is_active)
VALUES (
  '00000000-0000-0000-0000-000000490001',
  'Book Binding Configuration Branch 049',
  'Book Binding Configuration Address 049',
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
  ('00000000-0000-0000-0000-000000490011','authenticated','authenticated','configuration-customer-a-049@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490012','authenticated','authenticated','configuration-customer-b-049@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490013','authenticated','authenticated','configuration-branch-admin-049@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490014','authenticated','authenticated','configuration-inactive-049@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000490011','Configuration Customer A 049','customer',NULL,true),
  ('00000000-0000-0000-0000-000000490012','Configuration Customer B 049','customer',NULL,true),
  ('00000000-0000-0000-0000-000000490013','Configuration Branch Admin 049','branch_admin','00000000-0000-0000-0000-000000490001',true),
  ('00000000-0000-0000-0000-000000490014','Configuration Inactive 049','customer',NULL,false)
ON CONFLICT (id) DO UPDATE SET
  full_name = EXCLUDED.full_name,
  role = EXCLUDED.role,
  branch_id = EXCLUDED.branch_id,
  is_active = EXCLUDED.is_active;

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, book_title_line_count, book_name_count,
  total_pages, subtotal_amount, finishing_amount, addon_amount,
  total_amount, calculation_snapshot, uses_provisional_configuration,
  branch_locked_at, configuration_locked_at
)
VALUES
  ('00000000-0000-0000-0000-000000490101','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,77,100.00,10.00,5.00,115.00,'{"trusted":"unchanged"}',true,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490102','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft','short',2,1,1,10,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490103','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490104','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490105','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490106','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490107','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490108','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490109','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490110','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490111','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490112','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','bw_print','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490113','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','colored_print','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490114','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','photo_print','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490115','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','tarpaulin_printing','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490116','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490012','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490117','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,NULL,NULL),
  ('00000000-0000-0000-0000-000000490118','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','draft',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490119','00000000-0000-0000-0000-000000490001','00000000-0000-0000-0000-000000490011','book_binding','registered','processing',NULL,1,0,0,NULL,0,0,0,0,'{}',false,pg_catalog.now(),NULL);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope,
  original_file_name, mime_type, extension, size_bytes,
  original_bucket, original_object_path, page_count,
  validation_status
)
VALUES
  ('00000000-0000-0000-0000-000000490201','00000000-0000-0000-0000-000000490101',1,'registered','valid-book-049.pdf','application/pdf','pdf',1000,'order-files','test/049/valid-book',7,'valid'),
  ('00000000-0000-0000-0000-000000490202','00000000-0000-0000-0000-000000490102',1,'registered','multi-one-049.pdf','application/pdf','pdf',1000,'order-files','test/049/multi-one',4,'valid'),
  ('00000000-0000-0000-0000-000000490203','00000000-0000-0000-0000-000000490102',2,'registered','multi-two-049.pdf','application/pdf','pdf',1000,'order-files','test/049/multi-two',6,'valid'),
  ('00000000-0000-0000-0000-000000490204','00000000-0000-0000-0000-000000490104',1,'registered','pending-049.pdf','application/pdf','pdf',1000,'order-files','test/049/pending',NULL,'pending'),
  ('00000000-0000-0000-0000-000000490205','00000000-0000-0000-0000-000000490105',1,'registered','invalid-049.pdf','application/pdf','pdf',1000,'order-files','test/049/invalid',NULL,'invalid'),
  ('00000000-0000-0000-0000-000000490206','00000000-0000-0000-0000-000000490106',1,'registered','missing-analysis-049.pdf','application/pdf','pdf',1000,'order-files','test/049/missing',2,'valid'),
  ('00000000-0000-0000-0000-000000490207','00000000-0000-0000-0000-000000490107',1,'registered','queued-049.pdf','application/pdf','pdf',1000,'order-files','test/049/queued',2,'valid'),
  ('00000000-0000-0000-0000-000000490208','00000000-0000-0000-0000-000000490108',1,'registered','processing-049.pdf','application/pdf','pdf',1000,'order-files','test/049/processing',2,'valid'),
  ('00000000-0000-0000-0000-000000490209','00000000-0000-0000-0000-000000490109',1,'registered','failed-049.pdf','application/pdf','pdf',1000,'order-files','test/049/failed',2,'valid'),
  ('00000000-0000-0000-0000-000000490210','00000000-0000-0000-0000-000000490110',1,'registered','mismatch-049.pdf','application/pdf','pdf',1000,'order-files','test/049/mismatch',2,'valid'),
  ('00000000-0000-0000-0000-000000490211','00000000-0000-0000-0000-000000490111',1,'registered','contradictory-page-049.pdf','application/pdf','pdf',1000,'order-files','test/049/page',1,'valid');

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version,
  total_pages, error_code, error_message, started_at, completed_at
)
VALUES
  ('00000000-0000-0000-0000-000000490301','00000000-0000-0000-0000-000000490201','book_binding','completed','book-engine-049',7,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490302','00000000-0000-0000-0000-000000490202','book_binding','completed','book-engine-049',4,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490303','00000000-0000-0000-0000-000000490203','book_binding','completed','book-engine-049',6,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490307','00000000-0000-0000-0000-000000490207','book_binding','queued',NULL,NULL,NULL,NULL,NULL,NULL),
  ('00000000-0000-0000-0000-000000490308','00000000-0000-0000-0000-000000490208','book_binding','processing','book-engine-049',NULL,NULL,NULL,pg_catalog.now(),NULL),
  ('00000000-0000-0000-0000-000000490309','00000000-0000-0000-0000-000000490209','book_binding','failed','book-engine-049',NULL,'failed','safe failure',pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490310','00000000-0000-0000-0000-000000490210','bw_print','completed','bw-engine-049',2,NULL,NULL,pg_catalog.now(),pg_catalog.now()),
  ('00000000-0000-0000-0000-000000490311','00000000-0000-0000-0000-000000490211','book_binding','completed','book-engine-049',1,NULL,NULL,pg_catalog.now(),pg_catalog.now());

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, tier_code_snapshot,
  tier_name_snapshot, has_graphic, analysis_payload
)
VALUES (
  '00000000-0000-0000-0000-000000490311',
  1,
  'impossible',
  'Impossible Book Binding Page',
  false,
  '{}'
);

CREATE TEMP TABLE configuration_before_049 AS
SELECT pg_catalog.to_jsonb(submission_record) AS snapshot
FROM public.order_submissions AS submission_record
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000490101';

CREATE TEMP TABLE side_effects_before_049 AS
SELECT
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(a) ORDER BY a.id) FROM public.file_analyses AS a) AS analyses,
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p) ORDER BY p.id) FROM public.file_page_analyses AS p) AS pages,
  (SELECT pg_catalog.count(*) FROM public.submission_finishing_items) AS finishing_items,
  (SELECT pg_catalog.count(*) FROM public.submission_cost_items) AS cost_items,
  (SELECT pg_catalog.count(*) FROM public.payments) AS payments,
  (SELECT pg_catalog.count(*) FROM public.orders) AS orders,
  (SELECT pg_catalog.count(*) FROM public.queue_entries) AS queues,
  (SELECT pg_catalog.count(*) FROM public.order_estimates) AS estimates;

-- ============================================================
-- AUTHORIZATION, ELIGIBILITY, AND AFA READINESS
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000490011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101')$$,
  'an own valid completed-AFA Book Binding configuration can be read'
);

SELECT is(
  (
    SELECT pg_catalog.array_agg(key_record.key ORDER BY key_record.key)
    FROM pg_catalog.jsonb_object_keys(
      public.get_registered_customer_book_binding_configuration(
        '00000000-0000-0000-0000-000000490101'
      )
    ) AS key_record(key)
  ),
  ARRAY[
    'book_name_count', 'book_title_line_count', 'paper_size',
    'quantity', 'service_code', 'submission_id'
  ]::text[],
  'the getter returns exactly the six customer-safe configuration keys'
);

SELECT ok(
  (
    SELECT result_record.result ->> 'submission_id' =
        '00000000-0000-0000-0000-000000490101'
      AND result_record.result ->> 'service_code' = 'book_binding'
      AND result_record.result -> 'paper_size' = 'null'::jsonb
      AND result_record.result ->> 'quantity' = '1'
      AND result_record.result ->> 'book_title_line_count' = '0'
      AND result_record.result ->> 'book_name_count' = '0'
    FROM (
      SELECT public.get_registered_customer_book_binding_configuration(
        '00000000-0000-0000-0000-000000490101'
      ) AS result
    ) AS result_record
  ),
  'the getter returns the exact persisted safe configuration projection'
);

SELECT lives_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490102'::uuid,'long'::public.paper_size,3::integer,2::smallint,4::smallint)$$,
  'multi-file Book Binding configuration succeeds when every active file is valid and completed'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490103')$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'zero active files block configuration reading'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490103'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'zero active files block configuration mutation'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490104'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'pending file validation blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490105'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'invalid file validation blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490106'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'missing file analysis blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490107'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'queued file analysis blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490108'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'processing file analysis blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490109'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress Book Binding analysis is incomplete',
  'failed file analysis blocks configuration'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490110'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress persisted AFA results are inconsistent',
  'analysis service mismatch fails closed'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490111'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '55000',
  'SwiftPress persisted AFA results are inconsistent',
  'contradictory Book Binding page rows fail closed'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490112'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'B&W Print is outside the Book Binding configuration boundary'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490113'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'Colored Print is outside the Book Binding configuration boundary'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490114'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'Photo Print is outside the Book Binding configuration boundary'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490115'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'Tarpaulin Printing is outside the Book Binding configuration boundary'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490116')$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'cross-customer configuration access is blocked'
);

SELECT throws_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000499999')$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'unknown and cross-customer submissions share the same unavailable boundary'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490117'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'branch-unlocked setup is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490118'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'configuration-locked setup is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490119'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'P0002',
  'SwiftPress Book Binding configuration is unavailable',
  'non-draft setup is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,NULL::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  '22004',
  'SwiftPress Book Binding paper size must not be NULL',
  'NULL paper size setter input is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,'short'::public.paper_size,0::integer,0::smallint,0::smallint)$$,
  '22023',
  'SwiftPress Book Binding quantity must be positive',
  'quantity zero is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,'short'::public.paper_size,(-1)::integer,0::smallint,0::smallint)$$,
  '22023',
  'SwiftPress Book Binding quantity must be positive',
  'negative quantity is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,'short'::public.paper_size,1::integer,(-1)::smallint,0::smallint)$$,
  '22023',
  'SwiftPress Book Binding title-line count must be zero or positive',
  'negative title-line count is blocked'
);

SELECT throws_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,'short'::public.paper_size,1::integer,0::smallint,(-1)::smallint)$$,
  '22023',
  'SwiftPress Book Binding name count must be zero or positive',
  'negative name count is blocked'
);

RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000490013","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101')$$,
  '42501',
  'SwiftPress Book Binding configuration requires an active Registered Customer profile',
  'a Branch Admin is rejected'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000490014","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101')$$,
  '42501',
  'SwiftPress Book Binding configuration requires an active Registered Customer profile',
  'an inactive customer is rejected'
);
RESET ROLE;

-- ============================================================
-- FOUR-FIELD MUTATION AND SIDE-EFFECT ISOLATION
-- ============================================================

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000490011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  public.set_registered_customer_book_binding_configuration(
    '00000000-0000-0000-0000-000000490101'::uuid,
    'a4'::public.paper_size,
    9::integer,
    3::smallint,
    2::smallint
  ),
  '{"submission_id":"00000000-0000-0000-0000-000000490101","service_code":"book_binding","paper_size":"a4","quantity":9,"book_title_line_count":3,"book_name_count":2}'::jsonb,
  'an own valid Book Binding completed-AFA setup can be configured with the exact safe result'
);

RESET ROLE;

SELECT ok(
  (
    SELECT submission_record.paper_size = 'a4'::public.paper_size
      AND submission_record.quantity = 9
      AND submission_record.book_title_line_count = 3
      AND submission_record.book_name_count = 2
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  'the mutation persists exactly the four approved customer configuration values'
);

SELECT is(
  (
    SELECT submission_record.total_pages
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  77,
  'total_pages remains unchanged'
);

SELECT ok(
  (
    SELECT submission_record.subtotal_amount = 100.00
      AND submission_record.finishing_amount = 10.00
      AND submission_record.addon_amount = 5.00
      AND submission_record.total_amount = 115.00
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  'all monetary values remain unchanged'
);

SELECT is(
  (
    SELECT submission_record.calculation_snapshot
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  '{"trusted":"unchanged"}'::jsonb,
  'calculation_snapshot remains unchanged'
);

SELECT ok(
  (
    SELECT submission_record.uses_provisional_configuration
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  'the provisional-configuration flag remains unchanged'
);

SELECT ok(
  (
    SELECT before_record.snapshot - ARRAY[
        'paper_size', 'quantity', 'book_title_line_count',
        'book_name_count', 'updated_at'
      ]::text[] =
      pg_catalog.to_jsonb(submission_record) - ARRAY[
        'paper_size', 'quantity', 'book_title_line_count',
        'book_name_count', 'updated_at'
      ]::text[]
    FROM configuration_before_049 AS before_record
    CROSS JOIN public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  'branch lifecycle locks ownership service order type and every non-configuration business field remain unchanged'
);

SET LOCAL ROLE authenticated;

SELECT is(
  public.set_registered_customer_book_binding_configuration(
    '00000000-0000-0000-0000-000000490101'::uuid,
    'short'::public.paper_size,
    1::integer,
    0::smallint,
    0::smallint
  ) -> 'book_title_line_count',
  '0'::jsonb,
  'zero title-line count is accepted'
);

SELECT is(
  public.get_registered_customer_book_binding_configuration(
    '00000000-0000-0000-0000-000000490101'
  ) -> 'book_name_count',
  '0'::jsonb,
  'zero name count is accepted and persisted'
);

RESET ROLE;

CREATE TEMP TABLE idempotent_before_049 AS
SELECT pg_catalog.to_jsonb(submission_record) - 'updated_at' AS snapshot
FROM public.order_submissions AS submission_record
WHERE submission_record.id =
  '00000000-0000-0000-0000-000000490101';

SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.set_registered_customer_book_binding_configuration('00000000-0000-0000-0000-000000490101'::uuid,'short'::public.paper_size,1::integer,0::smallint,0::smallint)$$,
  'repeating an identical valid configuration safely succeeds'
);

RESET ROLE;

SELECT is(
  (
    SELECT before_record.snapshot
    FROM idempotent_before_049 AS before_record
  ),
  (
    SELECT pg_catalog.to_jsonb(submission_record) - 'updated_at'
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
      '00000000-0000-0000-0000-000000490101'
  ),
  'repeated identical configuration leaves the same business state'
);

SELECT is(
  (SELECT analyses FROM side_effects_before_049),
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(a) ORDER BY a.id) FROM public.file_analyses AS a),
  'configuration reads and mutations do not mutate AFA rows'
);

SELECT is(
  (SELECT pages FROM side_effects_before_049),
  (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p) ORDER BY p.id) FROM public.file_page_analyses AS p),
  'configuration reads and mutations create or mutate no AFA page rows'
);

SELECT is(
  (SELECT finishing_items FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.submission_finishing_items),
  'configuration creates no submission_finishing_items side effects'
);

SELECT is(
  (SELECT cost_items FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.submission_cost_items),
  'configuration creates no submission_cost_items side effects'
);

SELECT is(
  (SELECT payments FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.payments),
  'configuration creates no payment side effects'
);

SELECT is(
  (SELECT orders FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.orders),
  'configuration creates no finalized-order side effects'
);

SELECT is(
  (SELECT queues FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.queue_entries),
  'configuration creates no queue-entry side effects'
);

SELECT is(
  (SELECT estimates FROM side_effects_before_049),
  (SELECT pg_catalog.count(*) FROM public.order_estimates),
  'configuration creates no order-estimate side effects'
);

SELECT * FROM finish();

ROLLBACK;
