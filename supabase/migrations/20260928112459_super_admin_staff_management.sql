BEGIN;

DO $migration$
DECLARE v_role pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT * INTO v_role FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_super_admin_staff_owner';
  IF NOT FOUND THEN
    CREATE ROLE swiftpress_super_admin_staff_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOREPLICATION NOBYPASSRLS;
  ELSIF v_role.rolcanlogin OR v_role.rolinherit OR v_role.rolsuper
     OR v_role.rolcreatedb OR v_role.rolcreaterole OR v_role.rolreplication
     OR v_role.rolbypassrls THEN
    RAISE EXCEPTION 'Existing staff owner has unsafe role attributes' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members m
    WHERE m.member = 'swiftpress_super_admin_staff_owner'::pg_catalog.regrole
       OR (m.roleid = 'swiftpress_super_admin_staff_owner'::pg_catalog.regrole
           AND (m.member <> 'postgres'::pg_catalog.regrole OR m.inherit_option OR m.set_option))
  ) THEN
    RAISE EXCEPTION 'Existing staff owner has unexpected role membership' USING ERRCODE = '55000';
  END IF;
END;
$migration$;

COMMENT ON ROLE swiftpress_super_admin_staff_owner IS
  'Dedicated non-login owner for protected SwiftPress Super Admin Staff Management functions only.';
GRANT USAGE ON SCHEMA public TO swiftpress_super_admin_staff_owner;
GRANT USAGE ON TYPE public.user_role TO swiftpress_super_admin_staff_owner;
GRANT SELECT (id, name, address, is_active) ON public.branches TO swiftpress_super_admin_staff_owner;
-- PostgreSQL requires one UPDATE column privilege for SELECT ... FOR UPDATE.
-- SA-2 never writes branch rows; this grants only the row-lock capability.
GRANT UPDATE (updated_at) ON TABLE public.branches TO swiftpress_super_admin_staff_owner;
GRANT SELECT (id, full_name, role, branch_id, is_active, created_at, updated_at)
  ON public.profiles TO swiftpress_super_admin_staff_owner;
GRANT INSERT (id, full_name, role, branch_id, is_active)
  ON public.profiles TO swiftpress_super_admin_staff_owner;
GRANT UPDATE (branch_id, is_active) ON public.profiles TO swiftpress_super_admin_staff_owner;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(), public.current_user_role(), public.is_super_admin()
  TO swiftpress_super_admin_staff_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

CREATE FUNCTION public.get_super_admin_staff_management() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'display_name', (SELECT p.full_name FROM public.profiles p WHERE p.id = public.current_profile_id()),
    'counts', pg_catalog.jsonb_build_object(
      'total', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role),
      'active', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role AND is_active),
      'inactive', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role AND NOT is_active)
    ),
    'branches', COALESCE((SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('id', b.id, 'name', b.name, 'address', b.address,
        'is_active', b.is_active, 'current_branch_admin_profile_id', p.id)
      ORDER BY pg_catalog.lower(b.name), b.id)
      FROM public.branches b LEFT JOIN public.profiles p ON p.branch_id = b.id
        AND p.role = 'branch_admin'::public.user_role AND p.is_active), '[]'::jsonb),
    'staff', COALESCE((SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('profile_id', p.id, 'full_name', p.full_name,
        'branch_id', p.branch_id, 'branch_name', b.name, 'branch_is_active', b.is_active,
        'is_active', p.is_active, 'created_at', p.created_at, 'updated_at', p.updated_at)
      ORDER BY pg_catalog.lower(p.full_name), p.id)
      FROM public.profiles p JOIN public.branches b ON b.id = p.branch_id
      WHERE p.role = 'branch_admin'::public.user_role), '[]'::jsonb)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.replace_branch_admin(
  p_branch_id uuid, p_expected_current_admin_profile_id uuid,
  p_replacement_profile_id uuid, p_replacement_full_name text
) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_current uuid;
  v_replacement record;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_id IS NULL OR p_replacement_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch and replacement identity are required' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.branches WHERE id = p_branch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch not found' USING ERRCODE = '22023';
  END IF;
  SELECT id INTO v_current FROM public.profiles
    WHERE branch_id = p_branch_id AND role = 'branch_admin'::public.user_role AND is_active;
  IF v_current IS DISTINCT FROM p_expected_current_admin_profile_id THEN
    RAISE EXCEPTION 'Current administrator changed; refresh and retry' USING ERRCODE = '40001';
  END IF;
  SELECT id, role, branch_id, is_active INTO v_replacement FROM public.profiles
    WHERE id = p_replacement_profile_id FOR UPDATE;
  IF FOUND THEN
    IF v_replacement.role <> 'branch_admin'::public.user_role THEN
      RAISE EXCEPTION 'Replacement must already be a Branch Admin' USING ERRCODE = '22023';
    END IF;
    IF v_replacement.is_active AND
       (v_replacement.branch_id <> p_branch_id OR v_replacement.id IS DISTINCT FROM v_current) THEN
      RAISE EXCEPTION 'Active administrator cannot be moved' USING ERRCODE = '55000';
    END IF;
    IF v_replacement.id = v_current THEN
      RETURN p_replacement_profile_id;
    END IF;
  ELSIF p_replacement_full_name IS NULL OR pg_catalog.btrim(p_replacement_full_name) = '' THEN
    RAISE EXCEPTION 'Replacement name required' USING ERRCODE = '22023';
  END IF;
  IF v_current IS NOT NULL THEN
    UPDATE public.profiles SET is_active = false WHERE id = v_current;
  END IF;
  IF v_replacement.id IS NOT NULL THEN
    UPDATE public.profiles SET branch_id = p_branch_id, is_active = true
      WHERE id = p_replacement_profile_id;
  ELSE
    INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
      VALUES (p_replacement_profile_id, pg_catalog.btrim(p_replacement_full_name),
        'branch_admin'::public.user_role, p_branch_id, true);
  END IF;
  RETURN p_replacement_profile_id;
END;
$function$;

CREATE FUNCTION public.deactivate_branch_admin(p_profile_id uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_profile record;
  v_branch_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch Admin identity required' USING ERRCODE = '22023';
  END IF;
  SELECT branch_id INTO v_branch_id FROM public.profiles WHERE id = p_profile_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch Admin profile not found' USING ERRCODE = '22023';
  END IF;
  SELECT is_active INTO v_branch_active FROM public.branches WHERE id = v_branch_id FOR UPDATE;
  SELECT id, role, branch_id, is_active INTO v_profile FROM public.profiles WHERE id = p_profile_id FOR UPDATE;
  IF NOT FOUND OR v_profile.role <> 'branch_admin'::public.user_role THEN
    RAISE EXCEPTION 'Branch Admin profile required' USING ERRCODE = '22023';
  END IF;
  IF v_profile.branch_id IS DISTINCT FROM v_branch_id THEN
    RAISE EXCEPTION 'Staff assignment changed; refresh and retry' USING ERRCODE = '40001';
  END IF;
  IF NOT v_profile.is_active THEN RETURN; END IF;
  IF v_branch_active THEN
    RAISE EXCEPTION 'Replace the administrator or deactivate the branch first' USING ERRCODE = '55000';
  END IF;
  UPDATE public.profiles SET is_active = false WHERE id = p_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_super_admin_staff_management() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.replace_branch_admin(uuid,uuid,uuid,text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.deactivate_branch_admin(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_staff_management() TO authenticated;
GRANT EXECUTE ON FUNCTION public.replace_branch_admin(uuid,uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_branch_admin(uuid) TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_staff_owner;
GRANT swiftpress_super_admin_staff_owner TO postgres WITH INHERIT FALSE, SET TRUE;
ALTER FUNCTION public.get_super_admin_staff_management() OWNER TO swiftpress_super_admin_staff_owner;
ALTER FUNCTION public.replace_branch_admin(uuid,uuid,uuid,text) OWNER TO swiftpress_super_admin_staff_owner;
ALTER FUNCTION public.deactivate_branch_admin(uuid) OWNER TO swiftpress_super_admin_staff_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_staff_owner;
REVOKE swiftpress_super_admin_staff_owner FROM postgres;

COMMIT;
