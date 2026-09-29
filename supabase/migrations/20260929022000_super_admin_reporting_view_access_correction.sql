BEGIN;

DO $guard$
DECLARE v_reporting_owner pg_catalog.pg_roles%ROWTYPE;
BEGIN
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_class
      WHERE relnamespace = 'public'::pg_catalog.regnamespace AND relkind = 'r') <> 40 THEN
    RAISE EXCEPTION 'SA-5 view ACL correction requires exactly 40 public tables' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (SELECT 1 FROM (VALUES
      ('vw_daily_sales'), ('vw_service_performance'), ('vw_branch_performance'),
      ('vw_inventory_status'), ('vw_inventory_movement'), ('vw_tarpaulin_production'),
      ('vw_customer_activity'), ('vw_queue_performance')) AS required_view(name)
    LEFT JOIN pg_catalog.pg_class AS relation
      ON relation.oid = pg_catalog.to_regclass('public.' || required_view.name)
    WHERE relation.oid IS NULL OR relation.relkind <> 'v'
      OR pg_catalog.pg_get_userbyid(relation.relowner) <> 'swiftpress_registered_order_owner') THEN
    RAISE EXCEPTION 'SA-5 reporting view kind or ownership drifted' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_reporting_owner FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_super_admin_reporting_owner';
  IF NOT FOUND OR v_reporting_owner.rolcanlogin OR v_reporting_owner.rolinherit
    OR v_reporting_owner.rolsuper OR v_reporting_owner.rolcreatedb
    OR v_reporting_owner.rolcreaterole OR v_reporting_owner.rolreplication
    OR v_reporting_owner.rolbypassrls THEN
    RAISE EXCEPTION 'SA-5 reporting owner missing or unsafe' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = pg_catalog.to_regprocedure('public.get_super_admin_reports(uuid,date,date)')
      AND function_record.proowner = 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
      AND function_record.prorettype = 'jsonb'::pg_catalog.regtype
      AND function_record.provolatile = 's' AND function_record.prosecdef
      AND function_record.proconfig = ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'SA-5 protected report RPC contract drifted' USING ERRCODE = '55000';
  END IF;
  IF pg_catalog.to_regprocedure('public.current_user_role()') IS NULL
    OR pg_catalog.to_regprocedure('public.is_super_admin()') IS NULL THEN
    RAISE EXCEPTION 'SA-5 authorization helper missing' USING ERRCODE = '55000';
  END IF;
END;
$guard$;

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;
REVOKE ALL ON
  public.vw_daily_sales,
  public.vw_service_performance,
  public.vw_branch_performance,
  public.vw_inventory_status,
  public.vw_inventory_movement,
  public.vw_tarpaulin_production,
  public.vw_customer_activity,
  public.vw_queue_performance
FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON
  public.vw_daily_sales,
  public.vw_service_performance,
  public.vw_branch_performance,
  public.vw_inventory_status,
  public.vw_inventory_movement,
  public.vw_tarpaulin_production,
  public.vw_customer_activity,
  public.vw_queue_performance
TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
COMMIT;
