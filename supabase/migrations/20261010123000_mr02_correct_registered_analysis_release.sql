-- Human-approved MR-02 correction: Registered analyzer release expression only.
-- Effective baseline source matches the earlier immutable definition; reject drift.
BEGIN;
CREATE TEMP TABLE mr02_release_guard ON COMMIT DROP AS
SELECT p.oid,pg_catalog.to_jsonb(p)-'prosrc' AS metadata,
       pg_catalog.pg_get_functiondef(p.oid) AS definition,
       (SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public') AS schema_acl,
       (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(m) ORDER BY roleid,member,grantor)
        FROM pg_catalog.pg_auth_members m) AS memberships
FROM pg_catalog.pg_proc p WHERE p.oid='public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure;
DO $preflight$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM mr02_release_guard) OR
    pg_catalog.md5(pg_catalog.replace(pg_catalog.pg_get_functiondef('public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure),E'\r','')) IS DISTINCT FROM '2870ddcb03433dd3b8d47c8824a69e21' THEN
  RAISE EXCEPTION 'MR-02 protected function definition differs from inspected baseline' USING ERRCODE='55000';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p WHERE p.oid='public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure AND
   (pg_catalog.pg_get_userbyid(p.proowner) IS DISTINCT FROM 'swiftpress_file_analysis_owner'
    OR p.proacl IS DISTINCT FROM '{swiftpress_file_analysis_owner=X/swiftpress_file_analysis_owner,service_role=X/swiftpress_file_analysis_owner}'::aclitem[]
    OR NOT p.prosecdef OR p.provolatile<>'v' OR p.prokind<>'f'
    OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
    OR p.prorettype<>'jsonb'::regtype)) THEN
  RAISE EXCEPTION 'MR-02 protected function security metadata differs from baseline' USING ERRCODE='55000';
 END IF;
 IF pg_catalog.has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') OR EXISTS(
   SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole
   AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)) THEN
  RAISE EXCEPTION 'MR-02 temporary migration authority differs from baseline' USING ERRCODE='55000';
 END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$
DECLARE definition text; target text;
BEGIN
 definition:=pg_catalog.pg_get_functiondef('public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure);
 IF pg_catalog.md5(pg_catalog.replace(definition,E'\r','')) IS DISTINCT FROM '2870ddcb03433dd3b8d47c8824a69e21' THEN
  RAISE EXCEPTION 'MR-02 protected function changed during migration' USING ERRCODE='55000';
 END IF;
 target:=pg_catalog.replace(definition,'pg_catalog.greatest(attempt_count - 1, 0)','GREATEST(attempt_count - 1, 0)');
 IF target=definition THEN RAISE EXCEPTION 'MR-02 approved replacement was not found' USING ERRCODE='55000'; END IF;
 EXECUTE target;
 IF pg_catalog.pg_get_functiondef('public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure) IS DISTINCT FROM target THEN
  RAISE EXCEPTION 'MR-02 replacement changed more than the approved expression' USING ERRCODE='55000';
 END IF;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $verify$
BEGIN
 IF EXISTS(SELECT 1 FROM mr02_release_guard b JOIN pg_catalog.pg_proc p ON p.oid=b.oid
    WHERE (pg_catalog.to_jsonb(p)-'prosrc') IS DISTINCT FROM b.metadata) OR
    (SELECT schema_acl FROM mr02_release_guard) IS DISTINCT FROM
      (SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public') OR
    (SELECT memberships FROM mr02_release_guard) IS DISTINCT FROM
      (SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(m) ORDER BY roleid,member,grantor) FROM pg_catalog.pg_auth_members m) THEN
  RAISE EXCEPTION 'MR-02 replacement changed protected metadata or permanent authority' USING ERRCODE='55000';
 END IF;
END $verify$;
COMMIT;
