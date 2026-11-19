-- Unified Ordering: same per-call identity SELECT, reusable PL/pgSQL plan; no cached authorization result.
-- Full calculator/projection/security comparison: integrated-engineering-20261117 evidence.
-- No pricing, RLS policy, mutation, owner or lasting privilege change.
BEGIN;
CREATE TEMP TABLE unified_identity_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE unified_identity_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE unified_identity_metadata ON COMMIT DROP AS SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile,proisstrict,proleakproof,proparallel,procost FROM pg_proc WHERE oid='public.current_profile_id()'::regprocedure;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(pg_get_functiondef('public.current_profile_id()'::regprocedure))<> 'aa54084b8fb15ba8dc0521caf13b3fa4'
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Unified identity predecessor/installer differs' USING ERRCODE='PT409'; END IF;
END $guard$;
-- Transaction-scoped installer authority follows the existing protected-owner migration pattern.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.current_profile_id()
RETURNS uuid
LANGUAGE plpgsql
STABLE SECURITY DEFINER
CALLED ON NULL INPUT
PARALLEL UNSAFE
COST 100
SET search_path TO 'pg_catalog'
AS $candidate$
DECLARE v_profile_id uuid;
BEGIN
WITH request_context AS (
    SELECT
      NULLIF(
        pg_catalog.current_setting(
          'request.jwt.claims',
          true
        ),
        ''
      ) AS claims_json,
      NULLIF(
        pg_catalog.current_setting(
          'request.jwt.claim.sub',
          true
        ),
        ''
      ) AS legacy_subject
  ),
  request_subject AS (
    SELECT
      CASE
        WHEN claims_json IS NOT NULL THEN
          NULLIF(
            claims_json::pg_catalog.jsonb ->> 'sub',
            ''
          )
        ELSE
          legacy_subject
      END AS subject
    FROM request_context
  )
  SELECT profile_record.id INTO v_profile_id
  FROM public.profiles AS profile_record
  CROSS JOIN request_subject
  WHERE
    profile_record.id =
      request_subject.subject::pg_catalog.uuid
    AND profile_record.is_active = true AND (profile_record.role <> 'branch_admin'::public.user_role OR public.swiftpress_staff_operational_status(profile_record.id,profile_record.branch_id) = 'active');
RETURN v_profile_id;
END;
$candidate$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM unified_identity_members) UNION ALL (SELECT * FROM unified_identity_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspacl FROM pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM unified_identity_schema)
 OR NOT EXISTS(SELECT 1 FROM unified_identity_metadata b JOIN pg_proc p USING(oid) WHERE b.proowner=p.proowner AND b.proacl IS NOT DISTINCT FROM p.proacl AND b.proconfig IS NOT DISTINCT FROM p.proconfig AND b.prosecdef=p.prosecdef AND b.provolatile=p.provolatile AND b.proisstrict=p.proisstrict AND b.proleakproof=p.proleakproof AND b.proparallel=p.proparallel AND b.procost=p.procost)
 THEN RAISE EXCEPTION 'Unified identity security metadata changed' USING ERRCODE='PT409'; END IF;
END $verify$;
COMMIT;
