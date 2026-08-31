BEGIN;

-- The stale Colored re-analysis boundary runs as the isolated AFA owner and
-- must evaluate the same protected JWT/profile helpers as customer RPCs.
GRANT swiftpress_function_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

GRANT EXECUTE
ON FUNCTION public.current_profile_id()
TO swiftpress_file_analysis_owner;

GRANT EXECUTE
ON FUNCTION public.current_user_role()
TO swiftpress_file_analysis_owner;

RESET ROLE;

REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
