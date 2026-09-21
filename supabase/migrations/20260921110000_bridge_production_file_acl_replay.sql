BEGIN;

-- The frozen production-file migration transfers two authorization functions
-- and then reconciles their ACLs as postgres.  Preserve only inherited owner
-- authority for that bounded replay window; 20260921120500 removes it.
-- The intended protected owner is otherwise first established by 20260921120000,
-- so establish (or validate) that same role one migration earlier.
DO $owner$
DECLARE
  role_record pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT *
  INTO role_record
  FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_secure_file_authorization_owner';

  IF NOT FOUND THEN
    CREATE ROLE swiftpress_secure_file_authorization_owner
      NOLOGIN
      NOSUPERUSER
      NOCREATEDB
      NOCREATEROLE
      NOINHERIT
      NOREPLICATION
      NOBYPASSRLS;
  ELSIF role_record.rolcanlogin
     OR role_record.rolsuper
     OR role_record.rolcreatedb
     OR role_record.rolcreaterole
     OR role_record.rolinherit
     OR role_record.rolreplication
     OR role_record.rolbypassrls THEN
    RAISE EXCEPTION
      'Existing swiftpress_secure_file_authorization_owner has conflicting role attributes'
      USING ERRCODE = '55000';
  END IF;
END;
$owner$;

CREATE ROLE swiftpress_production_file_acl_replay_bridge
  NOSUPERUSER
  NOCREATEDB
  NOCREATEROLE
  NOINHERIT
  NOLOGIN
  NOBYPASSRLS;

GRANT swiftpress_secure_file_authorization_owner
TO swiftpress_production_file_acl_replay_bridge
WITH INHERIT TRUE, SET FALSE;

GRANT swiftpress_production_file_acl_replay_bridge
TO postgres
WITH INHERIT TRUE, SET FALSE;

COMMIT;
