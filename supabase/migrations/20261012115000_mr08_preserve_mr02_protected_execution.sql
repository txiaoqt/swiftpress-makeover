-- Human-authorized MR-02 prerequisite correction discovered during MR-08 replay.
-- Ownership was transferred before REVOKE/GRANT; non-superuser postgres needs explicit SET ROLE.
BEGIN;
CREATE TEMP TABLE mr08_acl_before ON COMMIT DROP AS
SELECT p.oid, pg_catalog.to_jsonb(p)-'proacl' AS metadata FROM pg_catalog.pg_proc p
WHERE p.oid IN ('public.swiftpress_colored_v7_evidence_valid(jsonb,numeric,text)'::regprocedure,
  'public.get_file_analyzer_colored_commercial_policy()'::regprocedure);
CREATE TEMP TABLE mr08_memberships_before ON COMMIT DROP AS SELECT * FROM pg_catalog.pg_auth_members;
DO $guard$
BEGIN
  IF (SELECT count(*) FROM mr08_acl_before) <> 2 OR
    (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
      WHERE oid='public.swiftpress_colored_v7_evidence_valid(jsonb,numeric,text)'::regprocedure)
      IS DISTINCT FROM 'swiftpress_colored_cost_owner' OR
    (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
      WHERE oid='public.get_file_analyzer_colored_commercial_policy()'::regprocedure)
      IS DISTINCT FROM 'swiftpress_file_analysis_owner' OR EXISTS (
      SELECT 1 FROM pg_catalog.pg_auth_members WHERE member='postgres'::regrole
      AND roleid IN ('swiftpress_colored_cost_owner'::regrole,'swiftpress_file_analysis_owner'::regrole)
      AND (grantor='postgres'::regrole OR inherit_option OR set_option)) THEN
    RAISE EXCEPTION 'MR-08 ACL prerequisite differs from inspected MR-02 baseline' USING ERRCODE='55000';
  END IF;
END $guard$;
GRANT swiftpress_colored_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_colored_cost_owner;
REVOKE ALL ON FUNCTION public.swiftpress_colored_v7_evidence_valid(jsonb,numeric,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_colored_v7_evidence_valid(jsonb,numeric,text)
  TO swiftpress_file_analysis_owner,swiftpress_registered_order_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
REVOKE ALL ON FUNCTION public.get_file_analyzer_colored_commercial_policy() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_file_analyzer_colored_commercial_policy() TO service_role;
RESET ROLE;
REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $verify$
BEGIN
  IF EXISTS (SELECT 1 FROM mr08_acl_before b JOIN pg_catalog.pg_proc p ON p.oid=b.oid
      WHERE pg_catalog.to_jsonb(p)-'proacl' IS DISTINCT FROM b.metadata) OR
    EXISTS ((SELECT * FROM mr08_memberships_before EXCEPT SELECT * FROM pg_catalog.pg_auth_members)
      UNION ALL (SELECT * FROM pg_catalog.pg_auth_members EXCEPT SELECT * FROM mr08_memberships_before)) OR
    pg_catalog.has_function_privilege('authenticated','public.swiftpress_colored_v7_evidence_valid(jsonb,numeric,text)','EXECUTE') OR
    pg_catalog.has_function_privilege('anon','public.get_file_analyzer_colored_commercial_policy()','EXECUTE') THEN
    RAISE EXCEPTION 'MR-08 ACL correction failed to preserve protected metadata or remove temporary authority' USING ERRCODE='55000';
  END IF;
END $verify$;
COMMIT;
