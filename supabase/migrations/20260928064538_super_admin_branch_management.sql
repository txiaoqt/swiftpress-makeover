BEGIN;

DO $migration$
DECLARE
  v_role pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT * INTO v_role
  FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_super_admin_branch_owner';

  IF NOT FOUND THEN
    CREATE ROLE swiftpress_super_admin_branch_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOREPLICATION NOBYPASSRLS;
  ELSIF v_role.rolcanlogin OR v_role.rolinherit OR v_role.rolsuper
     OR v_role.rolcreatedb OR v_role.rolcreaterole
     OR v_role.rolreplication OR v_role.rolbypassrls THEN
    RAISE EXCEPTION 'Existing swiftpress_super_admin_branch_owner has unsafe role attributes'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members AS membership
    WHERE membership.member = 'swiftpress_super_admin_branch_owner'::pg_catalog.regrole
       OR (
         membership.roleid = 'swiftpress_super_admin_branch_owner'::pg_catalog.regrole
         AND (
           membership.member <> 'postgres'::pg_catalog.regrole
           OR membership.inherit_option
           OR membership.set_option
         )
       )
  ) THEN
    RAISE EXCEPTION 'Existing swiftpress_super_admin_branch_owner has unexpected role membership'
      USING ERRCODE = '55000';
  END IF;
END;
$migration$;

COMMENT ON ROLE swiftpress_super_admin_branch_owner IS
  'Dedicated non-login owner for protected SwiftPress Super Admin Branch Management functions only.';

GRANT USAGE ON SCHEMA public TO swiftpress_super_admin_branch_owner;
GRANT USAGE ON TYPE public.user_role TO swiftpress_super_admin_branch_owner;
GRANT SELECT (id, name, address, is_active, created_at)
  ON public.branches TO swiftpress_super_admin_branch_owner;
GRANT INSERT (name, address, is_active)
  ON public.branches TO swiftpress_super_admin_branch_owner;
GRANT SELECT (id, full_name, role, branch_id, is_active)
  ON public.profiles TO swiftpress_super_admin_branch_owner;
GRANT INSERT (id, full_name, role, branch_id, is_active)
  ON public.profiles TO swiftpress_super_admin_branch_owner;
-- The helper owner must issue these EXECUTE grants. PostgreSQL ignores a
-- grant attempted by postgres without that owner's grant option.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION
  public.current_profile_id(), public.current_user_role(), public.is_super_admin()
  TO swiftpress_super_admin_branch_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

CREATE FUNCTION public.create_branch_with_admin(
  p_branch_name text,
  p_branch_address text,
  p_branch_admin_profile_id uuid,
  p_branch_admin_full_name text
) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_name IS NULL OR pg_catalog.btrim(p_branch_name) = '' OR
     p_branch_address IS NULL OR pg_catalog.btrim(p_branch_address) = '' OR
     p_branch_admin_profile_id IS NULL OR
     p_branch_admin_full_name IS NULL OR pg_catalog.btrim(p_branch_admin_full_name) = '' THEN
    RAISE EXCEPTION 'Branch and initial administrator details are required' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE id = p_branch_admin_profile_id) THEN
    RAISE EXCEPTION 'The supplied identity already has a SwiftPress profile' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.branches (name, address, is_active)
  VALUES (pg_catalog.btrim(p_branch_name), pg_catalog.btrim(p_branch_address), false)
  RETURNING id INTO v_branch_id;

  INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
  VALUES (p_branch_admin_profile_id, pg_catalog.btrim(p_branch_admin_full_name),
          'branch_admin'::public.user_role, v_branch_id, true);
  RETURN v_branch_id;
END;
$function$;

CREATE FUNCTION public.get_super_admin_branch_management() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'display_name', (SELECT p.full_name FROM public.profiles p WHERE p.id = public.current_profile_id()),
    'counts', pg_catalog.jsonb_build_object(
      'total', (SELECT pg_catalog.count(*) FROM public.branches),
      'active', (SELECT pg_catalog.count(*) FROM public.branches WHERE is_active),
      'inactive', (SELECT pg_catalog.count(*) FROM public.branches WHERE NOT is_active)
    ),
    'branches', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', b.id, 'name', b.name, 'address', b.address,
          'is_active', b.is_active, 'created_at', b.created_at,
          'branch_admin', CASE WHEN p.id IS NULL THEN NULL ELSE
            pg_catalog.jsonb_build_object('profile_id', p.id, 'full_name', p.full_name) END
        ) ORDER BY pg_catalog.lower(b.name), b.id)
      FROM public.branches b
      LEFT JOIN public.profiles p ON p.branch_id = b.id
        AND p.role = 'branch_admin'::public.user_role AND p.is_active
    ), '[]'::jsonb)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_branch_with_admin(text,text,uuid,text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_super_admin_branch_management() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_branch_with_admin(text,text,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_super_admin_branch_management() TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_branch_owner;
GRANT swiftpress_super_admin_branch_owner TO postgres WITH INHERIT FALSE, SET TRUE;
ALTER FUNCTION public.create_branch_with_admin(text,text,uuid,text)
  OWNER TO swiftpress_super_admin_branch_owner;
ALTER FUNCTION public.get_super_admin_branch_management()
  OWNER TO swiftpress_super_admin_branch_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_branch_owner;
REVOKE swiftpress_super_admin_branch_owner FROM postgres;

COMMIT;
