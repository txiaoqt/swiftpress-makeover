BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Authenticated profile and branch authorization helpers.
--
-- This migration creates the six approved authorization helpers
-- required by the final physical database contract:
--   - public.current_profile_id()
--   - public.current_user_role()
--   - public.current_branch_id()
--   - public.is_super_admin()
--   - public.is_branch_admin_for(uuid)
--   - public.can_access_branch(uuid)
--
-- The three profile-reading helpers fail closed when:
--   - no authenticated user identifier is present
--   - no matching SwiftPress profile exists
--   - the matching profile is inactive
--
-- The three boolean helpers expose only authorization decisions.
--
-- This migration intentionally does not:
--   - enable Row Level Security
--   - create RLS policies
--   - create branch or staff management workflows
--   - authorize anonymous or guest access
--   - modify profile role or branch assignments
--   - validate branch activation state
--   - create application tables, views, or seed data
--   - modify completed migrations or permanent tests
-- ============================================================

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT USAGE
ON TYPE public.user_role
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  role,
  branch_id,
  is_active
)
ON TABLE public.profiles
TO swiftpress_function_owner;

CREATE FUNCTION public.current_profile_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT profile_record.id
  FROM public.profiles AS profile_record
  WHERE profile_record.id = NULLIF(
    pg_catalog.current_setting(
      'request.jwt.claim.sub',
      true
    ),
    ''
  )::uuid
    AND profile_record.is_active = true;
$function$;

COMMENT ON FUNCTION public.current_profile_id() IS
  'Returns the active SwiftPress profile ID for the authenticated Supabase user, or NULL when no active profile exists.';

CREATE FUNCTION public.current_user_role()
RETURNS public.user_role
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT profile_record.role
  FROM public.profiles AS profile_record
  WHERE profile_record.id = NULLIF(
    pg_catalog.current_setting(
      'request.jwt.claim.sub',
      true
    ),
    ''
  )::uuid
    AND profile_record.is_active = true;
$function$;

COMMENT ON FUNCTION public.current_user_role() IS
  'Returns the active authenticated SwiftPress user role, or NULL when no active profile exists.';

CREATE FUNCTION public.current_branch_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT profile_record.branch_id
  FROM public.profiles AS profile_record
  WHERE profile_record.id = NULLIF(
    pg_catalog.current_setting(
      'request.jwt.claim.sub',
      true
    ),
    ''
  )::uuid
    AND profile_record.is_active = true;
$function$;

COMMENT ON FUNCTION public.current_branch_id() IS
  'Returns the branch assigned to the active authenticated SwiftPress profile, or NULL when no branch assignment exists.';

CREATE FUNCTION public.is_super_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT COALESCE(
    public.current_user_role() =
      'super_admin'::public.user_role,
    false
  );
$function$;

COMMENT ON FUNCTION public.is_super_admin() IS
  'Returns true only for the active authenticated SwiftPress Super Admin profile.';

CREATE FUNCTION public.is_branch_admin_for(
  p_branch_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT COALESCE(
    p_branch_id IS NOT NULL
    AND public.current_user_role() =
      'branch_admin'::public.user_role
    AND public.current_branch_id() = p_branch_id,
    false
  );
$function$;

COMMENT ON FUNCTION public.is_branch_admin_for(uuid) IS
  'Returns true only when the active authenticated profile is the Branch Admin assigned to the supplied branch.';

CREATE FUNCTION public.can_access_branch(
  p_branch_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT COALESCE(
    p_branch_id IS NOT NULL
    AND (
      public.is_super_admin()
      OR public.is_branch_admin_for(p_branch_id)
    ),
    false
  );
$function$;

COMMENT ON FUNCTION public.can_access_branch(uuid) IS
  'Returns true when the active authenticated profile is the Super Admin or the Branch Admin assigned to the supplied branch.';

REVOKE ALL
ON FUNCTION public.current_profile_id()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.current_user_role()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.current_branch_id()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.is_super_admin()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.is_branch_admin_for(uuid)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.can_access_branch(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.current_profile_id()
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.current_user_role()
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.current_branch_id()
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.is_super_admin()
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.is_branch_admin_for(uuid)
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.can_access_branch(uuid)
TO authenticated;

-- PostgreSQL requires the new function owner to have CREATE on
-- the containing schema during ownership transfer. The privilege
-- and role membership below are temporary and are revoked before
-- this transaction commits.
GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.current_profile_id()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.current_user_role()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.current_branch_id()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.is_super_admin()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.is_branch_admin_for(uuid)
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.can_access_branch(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;