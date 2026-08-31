BEGIN;

-- The function is owned by the isolated analysis role. Assume that owner only
-- for the ACL correction so PostgreSQL applies the grants to the function.
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

REVOKE ALL ON FUNCTION
  public.requeue_registered_customer_stale_colored_analyses(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.requeue_registered_customer_stale_colored_analyses(uuid)
TO authenticated;

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;

COMMIT;
