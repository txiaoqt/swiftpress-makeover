BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- ROLE EXISTENCE
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  'swiftpress_function_owner role exists'
);

-- ============================================================
-- EXACT SECURITY ATTRIBUTES
-- ============================================================

SELECT is(
  (
    SELECT rolcanlogin
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner cannot log in'
);

SELECT is(
  (
    SELECT rolinherit
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner does not inherit role privileges'
);

SELECT is(
  (
    SELECT rolsuper
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner is not a superuser'
);

SELECT is(
  (
    SELECT rolcreatedb
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner cannot create databases'
);

SELECT is(
  (
    SELECT rolcreaterole
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner cannot create roles'
);

SELECT is(
  (
    SELECT rolreplication
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner cannot initiate replication'
);

SELECT is(
  (
    SELECT rolbypassrls
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ),
  false,
  'swiftpress_function_owner cannot bypass Row Level Security'
);

SELECT * FROM finish();

ROLLBACK;
