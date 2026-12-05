-- Protected report views evaluate the shared order-submission policy in the report caller.
-- Preserve invoker RLS; permit only the existing NOLOGIN reporting owner to evaluate it.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE reporting_policy_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_reliability_rls_19688d7f5a7f(public.order_submissions)'::regprocedure
 AND NOT prosecdef AND provolatile='s' AND proowner='swiftpress_function_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']::text[])
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls)
 OR NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.vw_daily_sales','SELECT')
 THEN RAISE EXCEPTION 'Reporting policy authority requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_reliability_rls_19688d7f5a7f(public.order_submissions) TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM reporting_policy_members)
 UNION ALL (SELECT * FROM reporting_policy_members EXCEPT SELECT * FROM pg_auth_members))
 THEN RAISE EXCEPTION 'Reporting correction changed memberships' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
