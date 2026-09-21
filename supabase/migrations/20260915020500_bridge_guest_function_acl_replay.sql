BEGIN;

-- PostgreSQL 16 does not inherit owner authority through the frozen migration's
-- direct INHERIT FALSE membership.  This no-login bridge supplies only the
-- function-owner authority needed while the Guest RPCs are replaced and their
-- ACLs are reconciled.  20260916130500 removes this authority immediately.
CREATE ROLE swiftpress_guest_function_acl_replay_bridge
  NOSUPERUSER
  NOCREATEDB
  NOCREATEROLE
  NOINHERIT
  NOLOGIN
  NOBYPASSRLS;

GRANT swiftpress_function_owner
TO swiftpress_guest_function_acl_replay_bridge
WITH INHERIT TRUE, SET FALSE;

GRANT swiftpress_guest_function_acl_replay_bridge
TO postgres
WITH INHERIT TRUE, SET FALSE;

COMMIT;
