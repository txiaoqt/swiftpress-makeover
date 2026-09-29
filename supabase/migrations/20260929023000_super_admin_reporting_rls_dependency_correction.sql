BEGIN;

DO $guard$
DECLARE
  v_owner pg_catalog.pg_roles%ROWTYPE;
  v_views text[] := ARRAY[
    'vw_daily_sales','vw_service_performance','vw_branch_performance','vw_inventory_status',
    'vw_inventory_movement','vw_tarpaulin_production','vw_customer_activity','vw_queue_performance'];
BEGIN
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_class
      WHERE relnamespace='public'::pg_catalog.regnamespace AND relkind='r') <> 40 THEN
    RAISE EXCEPTION 'SA-5 dependency correction requires exactly 40 public tables' USING ERRCODE='55000';
  END IF;
  SELECT * INTO v_owner FROM pg_catalog.pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner';
  IF NOT FOUND OR v_owner.rolcanlogin OR v_owner.rolinherit OR v_owner.rolsuper
    OR v_owner.rolcreatedb OR v_owner.rolcreaterole OR v_owner.rolreplication OR v_owner.rolbypassrls THEN
    RAISE EXCEPTION 'SA-5 reporting owner missing or unsafe' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p
    WHERE p.oid=pg_catalog.to_regprocedure('public.get_super_admin_reports(uuid,date,date)')
      AND p.proowner='swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
      AND p.prorettype='jsonb'::pg_catalog.regtype AND p.provolatile='s' AND p.prosecdef
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'SA-5 protected report RPC contract drifted' USING ERRCODE='55000';
  END IF;
  IF NOT pg_catalog.has_function_privilege('authenticated','public.get_super_admin_reports(uuid,date,date)','EXECUTE')
    OR pg_catalog.has_function_privilege('anon','public.get_super_admin_reports(uuid,date,date)','EXECUTE')
    OR pg_catalog.has_function_privilege('service_role','public.get_super_admin_reports(uuid,date,date)','EXECUTE')
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_proc p
      CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) a
      WHERE p.oid='public.get_super_admin_reports(uuid,date,date)'::pg_catalog.regprocedure
        AND a.grantee=0 AND a.privilege_type='EXECUTE') THEN
    RAISE EXCEPTION 'SA-5 protected report RPC ACL drifted' USING ERRCODE='55000';
  END IF;

  IF EXISTS (SELECT 1 FROM pg_catalog.unnest(v_views) AS required(name)
    LEFT JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass('public.'||required.name)
    WHERE c.oid IS NULL OR c.relkind<>'v'
      OR c.relowner<>'swiftpress_registered_order_owner'::pg_catalog.regrole
      OR NOT pg_catalog.has_table_privilege('swiftpress_super_admin_reporting_owner',c.oid,'SELECT')
      OR pg_catalog.has_table_privilege('anon',c.oid,'SELECT')
      OR pg_catalog.has_table_privilege('authenticated',c.oid,'SELECT')
      OR pg_catalog.has_table_privilege('service_role',c.oid,'SELECT'))
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_class c
      CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(c.relacl,pg_catalog.acldefault('r',c.relowner))) a
      WHERE c.relnamespace='public'::pg_catalog.regnamespace AND c.relname=ANY(v_views)
        AND a.grantee=0 AND a.privilege_type='SELECT') THEN
    RAISE EXCEPTION 'SA-5 reporting view kind, owner or ACL drifted' USING ERRCODE='55000';
  END IF;

  IF EXISTS (SELECT 1 FROM (VALUES ('orders'),('payments'),('release_records'),('branch_inventory'),
    ('inventory_transactions'),('queue_entries'),('order_submissions')) AS required(name)
    LEFT JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass('public.'||required.name)
    WHERE c.oid IS NULL OR c.relkind<>'r' OR NOT c.relrowsecurity OR c.relforcerowsecurity) THEN
    RAISE EXCEPTION 'SA-5 reporting source RLS prerequisite drifted' USING ERRCODE='55000';
  END IF;

  IF EXISTS (SELECT 1 FROM (VALUES
    ('public.current_profile_id()','swiftpress_function_owner',true),
    ('public.current_user_role()','swiftpress_function_owner',true),
    ('public.current_branch_id()','swiftpress_function_owner',true),
    ('public.is_super_admin()','swiftpress_function_owner',false),
    ('public.is_branch_admin_for(uuid)','swiftpress_function_owner',false),
    ('public.can_access_branch(uuid)','swiftpress_function_owner',false),
    ('public.swiftpress_is_service_role_request()','swiftpress_registered_order_owner',false),
    ('public.swiftpress_standard_lane_requires_registered(uuid)','postgres',false))
    AS required(signature,owner_name,is_definer)
    LEFT JOIN pg_catalog.pg_proc p ON p.oid=pg_catalog.to_regprocedure(required.signature)
    WHERE p.oid IS NULL OR pg_catalog.pg_get_userbyid(p.proowner)<>required.owner_name
      OR p.prosecdef<>required.is_definer OR p.provolatile<>'s'
      OR p.proconfig<>ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'SA-5 RLS helper ownership or security contract drifted' USING ERRCODE='55000';
  END IF;
  IF NOT pg_catalog.has_function_privilege('swiftpress_super_admin_reporting_owner','public.current_user_role()','EXECUTE')
    OR NOT pg_catalog.has_function_privilege('swiftpress_super_admin_reporting_owner','public.is_super_admin()','EXECUTE') THEN
    RAISE EXCEPTION 'Existing SA-5 authorization helper grants drifted' USING ERRCODE='55000';
  END IF;

  IF EXISTS (SELECT 1 FROM (VALUES ('orders','orders_sa5_reporting_select'),
    ('queue_entries','queue_entries_sa5_reporting_select')) AS required(table_name,policy_name)
    LEFT JOIN pg_catalog.pg_policy p ON p.polrelid=pg_catalog.to_regclass('public.'||required.table_name)
      AND p.polname=required.policy_name
    WHERE p.oid IS NULL OR p.polcmd<>'r' OR NOT p.polpermissive
      OR p.polroles<>ARRAY['swiftpress_super_admin_reporting_owner'::pg_catalog.regrole::oid]
      OR pg_catalog.pg_get_expr(p.polqual,p.polrelid) NOT LIKE '%is_super_admin()%') THEN
    RAISE EXCEPTION 'Existing SA-5 direct source SELECT policy drifted' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_policy p JOIN pg_catalog.pg_class c ON c.oid=p.polrelid
    WHERE c.relnamespace='public'::pg_catalog.regnamespace
      AND p.polname IN ('payments_sa5_reporting_view_select','release_records_sa5_reporting_view_select',
        'branch_inventory_sa5_reporting_view_select','inventory_transactions_sa5_reporting_view_select'))
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
      WHERE p.polrelid='public.order_submissions'::pg_catalog.regclass
        AND 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole=ANY(p.polroles)) THEN
    RAISE EXCEPTION 'Unexpected pre-existing SA-5 view-owner or submission policy' USING ERRCODE='55000';
  END IF;
END;
$guard$;

-- Policy expressions execute in the SA-5 function-owner context even though
-- the default-mode views select registered-order-owner RLS policies.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_branch_id(),
  public.is_branch_admin_for(uuid),public.can_access_branch(uuid)
  TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request()
  TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT EXECUTE ON FUNCTION public.swiftpress_standard_lane_requires_registered(uuid)
  TO swiftpress_super_admin_reporting_owner;

GRANT SELECT (id,order_type,customer_id,guest_session_id,service_code,queue_lane,processing_started_at)
  ON public.orders TO swiftpress_super_admin_reporting_owner;
GRANT SELECT (id,branch_id,customer_id,order_type,guest_session_id,service_code,status,configuration_locked_at)
  ON public.order_submissions TO swiftpress_super_admin_reporting_owner;

CREATE POLICY payments_sa5_reporting_view_select ON public.payments
  FOR SELECT TO swiftpress_registered_order_owner
  USING (CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::pg_catalog.name AND public.is_super_admin());
CREATE POLICY release_records_sa5_reporting_view_select ON public.release_records
  FOR SELECT TO swiftpress_registered_order_owner
  USING (CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::pg_catalog.name AND public.is_super_admin());
CREATE POLICY branch_inventory_sa5_reporting_view_select ON public.branch_inventory
  FOR SELECT TO swiftpress_registered_order_owner
  USING (CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::pg_catalog.name AND public.is_super_admin());
CREATE POLICY inventory_transactions_sa5_reporting_view_select ON public.inventory_transactions
  FOR SELECT TO swiftpress_registered_order_owner
  USING (CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::pg_catalog.name AND public.is_super_admin());

DO $postcondition$
BEGIN
  IF EXISTS (SELECT 1 FROM (VALUES ('public.current_profile_id()'),('public.current_user_role()'),
    ('public.current_branch_id()'),('public.is_super_admin()'),('public.is_branch_admin_for(uuid)'),
    ('public.can_access_branch(uuid)'),('public.swiftpress_is_service_role_request()'),
    ('public.swiftpress_standard_lane_requires_registered(uuid)')) AS required(signature)
    WHERE NOT pg_catalog.has_function_privilege('swiftpress_super_admin_reporting_owner',required.signature,'EXECUTE')) THEN
    RAISE EXCEPTION 'SA-5 owner lacks required RLS helper EXECUTE' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES ('payments','payments_sa5_reporting_view_select'),
    ('release_records','release_records_sa5_reporting_view_select'),
    ('branch_inventory','branch_inventory_sa5_reporting_view_select'),
    ('inventory_transactions','inventory_transactions_sa5_reporting_view_select'))
    AS required(table_name,policy_name)
    LEFT JOIN pg_catalog.pg_policy p ON p.polrelid=pg_catalog.to_regclass('public.'||required.table_name)
      AND p.polname=required.policy_name
    WHERE p.oid IS NULL OR p.polcmd<>'r' OR NOT p.polpermissive
      OR p.polroles<>ARRAY['swiftpress_registered_order_owner'::pg_catalog.regrole::oid]
      OR pg_catalog.pg_get_expr(p.polqual,p.polrelid) NOT LIKE '%CURRENT_USER%'
      OR pg_catalog.pg_get_expr(p.polqual,p.polrelid) NOT LIKE '%swiftpress_super_admin_reporting_owner%'
      OR pg_catalog.pg_get_expr(p.polqual,p.polrelid) NOT LIKE '%is_super_admin()%'
      OR pg_catalog.pg_get_expr(p.polqual,p.polrelid) NOT LIKE '% AND %') THEN
    RAISE EXCEPTION 'SA-5 view-owner reporting policy contract incomplete' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
    WHERE p.polrelid='public.order_submissions'::pg_catalog.regclass
      AND 'swiftpress_super_admin_reporting_owner'::pg_catalog.regrole=ANY(p.polroles))
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_class c
      WHERE c.relnamespace='public'::pg_catalog.regnamespace AND c.relkind='r'
        AND (pg_catalog.has_table_privilege('swiftpress_super_admin_reporting_owner',c.oid,'INSERT')
          OR pg_catalog.has_table_privilege('swiftpress_super_admin_reporting_owner',c.oid,'UPDATE')
          OR pg_catalog.has_table_privilege('swiftpress_super_admin_reporting_owner',c.oid,'DELETE')))
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m
      WHERE m.member='postgres'::pg_catalog.regrole
        AND m.roleid IN ('swiftpress_function_owner'::pg_catalog.regrole,
          'swiftpress_registered_order_owner'::pg_catalog.regrole)
        AND (m.inherit_option OR m.set_option)) THEN
    RAISE EXCEPTION 'SA-5 dependency correction broadened mutation, submission RLS or role membership' USING ERRCODE='55000';
  END IF;
END;
$postcondition$;

NOTIFY pgrst, 'reload schema';
COMMIT;
