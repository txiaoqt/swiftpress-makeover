BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected-function ownership security foundation.
--
-- This migration creates the dedicated non-login role that will
-- own later approved SwiftPress protected database functions.
--
-- PostgreSQL roles are cluster-level objects and may survive a
-- local database recreation. Creation is therefore conditional.
-- An existing role must already satisfy the complete approved
-- security contract; otherwise this migration fails closed.
--
-- This migration intentionally does not:
--   - create any database function or trigger
--   - grant role membership
--   - grant table, schema, sequence, or function privileges
--   - alter default privileges
--   - enable Row Level Security
--   - create policies, views, or seed data
-- ============================================================

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
  ) THEN
    EXECUTE
      'CREATE ROLE swiftpress_function_owner '
      'NOSUPERUSER NOCREATEDB NOCREATEROLE '
      'NOINHERIT NOLOGIN NOREPLICATION NOBYPASSRLS';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner'
      AND (
        rolcanlogin
        OR rolinherit
        OR rolsuper
        OR rolcreatedb
        OR rolcreaterole
        OR rolreplication
        OR rolbypassrls
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_function_owner exists with unsafe role attributes';
  END IF;
END;
$$;

COMMENT ON ROLE swiftpress_function_owner IS
  'Dedicated non-login owner for approved SwiftPress protected database functions.';

COMMIT;
