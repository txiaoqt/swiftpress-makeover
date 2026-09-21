BEGIN;

-- The function-owner replay window is complete.  Rotate the same no-login
-- bridge to the file-analysis owner only for the immediately following frozen
-- migration, whose final Guest analysis ACL reconciliation runs after RESET
-- ROLE and direct membership revocation.
REVOKE swiftpress_guest_function_acl_replay_bridge FROM postgres;
REVOKE swiftpress_function_owner
FROM swiftpress_guest_function_acl_replay_bridge;

GRANT swiftpress_file_analysis_owner
TO swiftpress_guest_function_acl_replay_bridge
WITH INHERIT TRUE, SET FALSE;

GRANT swiftpress_guest_function_acl_replay_bridge
TO postgres
WITH INHERIT TRUE, SET FALSE;

COMMIT;
