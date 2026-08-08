BEGIN;

-- Temporarily restore only the privileges required for the protected
-- function owner to replace its existing authorization-reader functions.
GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.current_profile_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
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
  SELECT profile_record.id
  FROM public.profiles AS profile_record
  CROSS JOIN request_subject
  WHERE
    profile_record.id =
      request_subject.subject::pg_catalog.uuid
    AND profile_record.is_active = true;
$function$;

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS public.user_role
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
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
  SELECT profile_record.role
  FROM public.profiles AS profile_record
  CROSS JOIN request_subject
  WHERE
    profile_record.id =
      request_subject.subject::pg_catalog.uuid
    AND profile_record.is_active = true;
$function$;

CREATE OR REPLACE FUNCTION public.current_branch_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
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
  SELECT profile_record.branch_id
  FROM public.profiles AS profile_record
  CROSS JOIN request_subject
  WHERE
    profile_record.id =
      request_subject.subject::pg_catalog.uuid
    AND profile_record.is_active = true;
$function$;

RESET ROLE;

-- Restore the original fail-closed protected-owner boundary.
REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;