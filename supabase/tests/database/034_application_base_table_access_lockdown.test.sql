BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- EXACT SWIFTPRESS APPLICATION TABLE SET
-- ============================================================

CREATE TEMP TABLE expected_application_tables (
  table_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_application_tables (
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
  ('staff_notifications'),
  ('push_subscriptions'),
  ('branch_inventory'),
  ('inventory_usage_rules'),
  ('inventory_transactions');

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables
  ),
  41::bigint,
  'the access-lockdown contract contains exactly 41 application tables'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables AS expected
    WHERE pg_catalog.to_regclass(
      pg_catalog.format(
        'public.%I',
        expected.table_name
      )
    ) IS NOT NULL
  ),
  41::bigint,
  'all 41 approved application tables exist'
);

-- ============================================================
-- DIRECT TABLE ACL CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables AS expected
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.nspname = 'public'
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
    LEFT JOIN pg_catalog.pg_roles AS grantee_role
      ON grantee_role.oid =
        acl_record.grantee
    WHERE
      acl_record.grantee = 0
      OR grantee_role.rolname IN (
        'anon',
        'authenticated'
      )
  ),
  0::bigint,
  'PUBLIC, anon, and authenticated have no direct table ACL on the 41 application tables'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.column_privileges
      AS column_privilege
    JOIN expected_application_tables AS expected
      ON expected.table_name =
        column_privilege.table_name
    WHERE column_privilege.table_schema = 'public'
      AND column_privilege.grantee IN (
        'PUBLIC',
        'anon',
        'authenticated'
      )
  ),
  0::bigint,
  'PUBLIC, anon, and authenticated have no residual column privileges on application tables'
);

-- ============================================================
-- EFFECTIVE APPLICATION-ROLE PRIVILEGES
-- ============================================================

CREATE TEMP TABLE checked_table_privileges (
  privilege_name text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO checked_table_privileges (
  privilege_name
)
VALUES
  ('SELECT'),
  ('INSERT'),
  ('UPDATE'),
  ('DELETE'),
  ('TRUNCATE'),
  ('REFERENCES'),
  ('TRIGGER');

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables AS expected
    CROSS JOIN checked_table_privileges
      AS checked_privilege
    WHERE pg_catalog.has_table_privilege(
      'anon',
      pg_catalog.format(
        'public.%I',
        expected.table_name
      ),
      checked_privilege.privilege_name
    )
  ),
  0::bigint,
  'anon has no effective direct application-table privileges'
);

SELECT is(
  (
    SELECT count(*)
    FROM expected_application_tables AS expected
    CROSS JOIN checked_table_privileges
      AS checked_privilege
    WHERE pg_catalog.has_table_privilege(
      'authenticated',
      pg_catalog.format(
        'public.%I',
        expected.table_name
      ),
      checked_privilege.privilege_name
    )
  ),
  0::bigint,
  'authenticated has no effective direct application-table privileges'
);

-- ============================================================
-- AUTHORIZATION-HELPER EXECUTION MUST SURVIVE
-- ============================================================

CREATE TEMP TABLE expected_authenticated_helpers (
  function_identity text PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO expected_authenticated_helpers (
  function_identity
)
VALUES
  ('public.current_profile_id()'),
  ('public.current_user_role()'),
  ('public.current_branch_id()'),
  ('public.is_super_admin()'),
  ('public.is_branch_admin_for(uuid)'),
  ('public.can_access_branch(uuid)');

SELECT is(
  (
    SELECT count(*)
    FROM expected_authenticated_helpers
      AS helper
    WHERE pg_catalog.has_function_privilege(
      'authenticated',
      helper.function_identity,
      'EXECUTE'
    )
  ),
  6::bigint,
  'authenticated retains EXECUTE on all six approved authorization helpers'
);

SELECT * FROM finish();

ROLLBACK;