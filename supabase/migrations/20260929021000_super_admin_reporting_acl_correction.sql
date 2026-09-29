BEGIN;

-- SA-5's initial local migration created the protected objects, but grants
-- issued by a role other than each object's owner did not change their ACLs.
-- Correct only those grants under the established owners.
DO $guard$
DECLARE v_owner pg_catalog.pg_roles%ROWTYPE;
BEGIN
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_class
      WHERE relnamespace = 'public'::pg_catalog.regnamespace AND relkind = 'r') <> 40 THEN
    RAISE EXCEPTION 'SA-5 ACL correction requires exactly 40 public tables' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_owner FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_super_admin_reporting_owner';
  IF NOT FOUND OR v_owner.rolcanlogin OR v_owner.rolinherit OR v_owner.rolsuper
    OR v_owner.rolcreatedb OR v_owner.rolcreaterole OR v_owner.rolreplication
    OR v_owner.rolbypassrls THEN
    RAISE EXCEPTION 'SA-5 reporting owner missing or unsafe' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m
    WHERE m.member = 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
       OR (m.roleid = 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
         AND (m.member <> 'postgres'::pg_catalog.regrole OR m.inherit_option OR m.set_option))) THEN
    RAISE EXCEPTION 'SA-5 reporting owner membership drifted' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p
    WHERE p.oid = pg_catalog.to_regprocedure('public.get_super_admin_reports(uuid,date,date)')
      AND p.proowner = 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
      AND p.prosecdef AND p.provolatile = 's'
      AND p.prorettype = 'jsonb'::pg_catalog.regtype
      AND p.proconfig = ARRAY['search_path=pg_catalog']::text[]
      AND p.pronargs = 3) THEN
    RAISE EXCEPTION 'SA-5 protected report function contract drifted' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_function_owner' AND NOT rolcanlogin AND NOT rolinherit
      AND NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole
      AND NOT rolreplication AND NOT rolbypassrls) THEN
    RAISE EXCEPTION 'Established helper owner missing or unsafe' USING ERRCODE = '55000';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p
    WHERE p.oid = pg_catalog.to_regprocedure('public.current_user_role()')
      AND p.proowner = 'swiftpress_function_owner'::pg_catalog.regrole
      AND p.prosecdef AND p.provolatile = 's'
      AND p.prorettype = 'public.user_role'::pg_catalog.regtype
      AND p.proconfig = ARRAY['search_path=pg_catalog']::text[])
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p
      WHERE p.oid = pg_catalog.to_regprocedure('public.is_super_admin()')
        AND p.proowner = 'swiftpress_function_owner'::pg_catalog.regrole
        AND NOT p.prosecdef AND p.provolatile = 's'
        AND p.prorettype = 'boolean'::pg_catalog.regtype
        AND p.proconfig = ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'SA-5 authorization helper ownership or security drifted' USING ERRCODE = '55000';
  END IF;
END;
$guard$;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_user_role(), public.is_super_admin()
  TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_super_admin_reporting_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_super_admin_reporting_owner;
REVOKE ALL ON FUNCTION public.get_super_admin_reports(uuid,date,date)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_reports(uuid,date,date)
  TO authenticated;
RESET ROLE;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
COMMIT;
