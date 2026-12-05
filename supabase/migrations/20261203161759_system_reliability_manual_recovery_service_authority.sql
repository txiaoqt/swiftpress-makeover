-- Preserve the explicit service-role guard; grant only its boolean predicate
-- to the existing NOLOGIN/non-BYPASSRLS analysis owner. No browser/data grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE recovery_authority_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_is_service_role_request()'::regprocedure
  AND proowner='swiftpress_registered_order_owner'::regrole AND NOT prosecdef AND md5(prosrc)='aa00b56844392b4afe9fefd8e63022b4')
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_file_analysis_owner' AND (rolcanlogin OR rolsuper OR rolbypassrls))
 THEN RAISE EXCEPTION 'Service predicate authority requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request() TO swiftpress_file_analysis_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM recovery_authority_members)
 UNION ALL (SELECT * FROM recovery_authority_members EXCEPT SELECT * FROM pg_auth_members))
 THEN RAISE EXCEPTION 'Service recovery role memberships changed' USING ERRCODE='55000';END IF;
END $post$;
COMMIT;
