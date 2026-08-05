BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected branch activation and deactivation foundation
--
-- Approved objectives:
--   1. Activate an existing branch only when exactly one active
--      Branch Admin is assigned.
--   2. Deactivate an existing branch without deleting or
--      rewriting historical records.
--
-- This migration intentionally does not:
--   - create branches or Supabase Authentication users
--   - create, replace, activate, or deactivate Branch Admin profiles
--   - pause or resume branch queues
--   - recalculate order estimates
--   - enable Row Level Security or create policies
--   - create tables, triggers, views, or seed data
-- ============================================================

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (id, is_active)
ON TABLE public.branches
TO swiftpress_function_owner;

GRANT UPDATE (is_active)
ON TABLE public.branches
TO swiftpress_function_owner;

CREATE FUNCTION public.activate_branch(
    p_branch_id uuid
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
    v_branch_is_active boolean;
    v_active_branch_admin_count bigint;
BEGIN
    IF NOT public.is_super_admin() THEN
        RAISE EXCEPTION
            'SwiftPress branch lifecycle operations require an active Super Admin profile'
            USING
                ERRCODE = '42501',
                HINT =
                    'Authenticate as the active SwiftPress Super Admin before changing branch activation.';
    END IF;

    IF p_branch_id IS NULL THEN
        RAISE EXCEPTION
            'SwiftPress branch identifier must not be NULL'
            USING ERRCODE = '22004';
    END IF;

    SELECT branch_record.is_active
    INTO v_branch_is_active
    FROM public.branches AS branch_record
    WHERE branch_record.id = p_branch_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            USING
                MESSAGE = pg_catalog.format(
                    'SwiftPress branch %s does not exist',
                    p_branch_id
                ),
                ERRCODE = 'P0002';
    END IF;

    SELECT pg_catalog.count(profile_record.id)
    INTO v_active_branch_admin_count
    FROM public.profiles AS profile_record
    WHERE profile_record.branch_id = p_branch_id
      AND profile_record.role = 'branch_admin'::public.user_role
      AND profile_record.is_active = true;

    IF v_active_branch_admin_count <> 1 THEN
        RAISE EXCEPTION
            USING
                MESSAGE = pg_catalog.format(
                    'SwiftPress branch %s requires exactly one active Branch Admin before activation; found %s',
                    p_branch_id,
                    v_active_branch_admin_count
                ),
                ERRCODE = '55000',
                HINT =
                    'Assign exactly one active Branch Admin through the approved protected staff-management workflow.';
    END IF;

    IF NOT v_branch_is_active THEN
        UPDATE public.branches
        SET is_active = true
        WHERE id = p_branch_id;
    END IF;
END;
$function$;

COMMENT ON FUNCTION public.activate_branch(uuid) IS
'Activates an existing SwiftPress branch after active Super Admin authorization and verification that exactly one active Branch Admin is assigned.';

CREATE FUNCTION public.deactivate_branch(
    p_branch_id uuid
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
    v_branch_is_active boolean;
BEGIN
    IF NOT public.is_super_admin() THEN
        RAISE EXCEPTION
            'SwiftPress branch lifecycle operations require an active Super Admin profile'
            USING
                ERRCODE = '42501',
                HINT =
                    'Authenticate as the active SwiftPress Super Admin before changing branch activation.';
    END IF;

    IF p_branch_id IS NULL THEN
        RAISE EXCEPTION
            'SwiftPress branch identifier must not be NULL'
            USING ERRCODE = '22004';
    END IF;

    SELECT branch_record.is_active
    INTO v_branch_is_active
    FROM public.branches AS branch_record
    WHERE branch_record.id = p_branch_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            USING
                MESSAGE = pg_catalog.format(
                    'SwiftPress branch %s does not exist',
                    p_branch_id
                ),
                ERRCODE = 'P0002';
    END IF;

    IF v_branch_is_active THEN
        UPDATE public.branches
        SET is_active = false
        WHERE id = p_branch_id;
    END IF;
END;
$function$;

COMMENT ON FUNCTION public.deactivate_branch(uuid) IS
'Deactivates an existing SwiftPress branch after active Super Admin authorization without deleting branch or historical records.';

REVOKE ALL
ON FUNCTION public.activate_branch(uuid)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.deactivate_branch(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.activate_branch(uuid)
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.deactivate_branch(uuid)
TO authenticated;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.activate_branch(uuid)
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.deactivate_branch(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;