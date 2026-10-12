-- Architecture-authorized MR-08 correction: total_amount only; preserve the prior closed_at grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE mr08_report_proc_before ON COMMIT DROP AS
  SELECT to_jsonb(p) metadata FROM pg_proc p
  WHERE oid IN ('public.get_super_admin_reports(uuid,date,date)'::regprocedure, 'public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure);
CREATE TEMP TABLE mr08_report_policy_before ON COMMIT DROP AS
  SELECT to_jsonb(p) metadata FROM pg_policy p WHERE polrelid='public.orders'::regclass;
CREATE TEMP TABLE mr08_report_roles_before ON COMMIT DROP AS SELECT to_jsonb(r) metadata FROM pg_roles r;
CREATE TEMP TABLE mr08_report_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE mr08_report_schema_before ON COMMIT DROP AS
  SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE mr08_report_table_before ON COMMIT DROP AS
  SELECT relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE oid='public.orders'::regclass;
CREATE TEMP TABLE mr08_report_column_before ON COMMIT DROP AS
  SELECT a.attnum,x.* FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x
  WHERE a.attrelid='public.orders'::regclass AND a.attnum>0 AND NOT a.attisdropped;
DO $preflight$
DECLARE v_columns text[]; v_expected text[] := ARRAY[
  'branch_id','closed_at','created_at','customer_id','guest_session_id','id','order_type',
  'processing_started_at','queue_lane','service_code','status'];
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner'
      AND NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls))
    OR NOT EXISTS (SELECT 1 FROM pg_class WHERE oid='public.orders'::regclass
      AND relowner='postgres'::regrole AND relrowsecurity AND NOT relforcerowsecurity)
    OR has_table_privilege('swiftpress_super_admin_reporting_owner','public.orders',
      'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
    OR has_schema_privilege('swiftpress_super_admin_reporting_owner','public','CREATE')
    OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure
      AND proowner='swiftpress_super_admin_reporting_owner'::regrole AND prosecdef
      AND proconfig=ARRAY['search_path=pg_catalog'] AND provolatile='s' AND proparallel='u'
      AND NOT proleakproof AND NOT proretset AND pronargdefaults=0
      AND md5(replace(pg_get_functiondef(oid),chr(13),''))='a9079fb4a7d2a986ef561a53bcfee1dc')
    OR (SELECT count(*) FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) x
      WHERE p.oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure)<>2
    OR EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) x
      WHERE p.oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure
      AND (x.privilege_type<>'EXECUTE' OR x.is_grantable
        OR x.grantor<>'swiftpress_super_admin_reporting_owner'::regrole
        OR x.grantee NOT IN ('swiftpress_super_admin_reporting_owner'::regrole,'authenticated'::regrole)))
    OR NOT EXISTS (SELECT 1 FROM pg_policy WHERE polrelid='public.orders'::regclass
      AND polname='orders_sa5_reporting_select' AND polcmd='r' AND polpermissive
      AND polroles=ARRAY['swiftpress_super_admin_reporting_owner'::regrole::oid]
      AND pg_get_expr(polqual,polrelid)='public.is_super_admin()' AND polwithcheck IS NULL)
    OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure
      AND proowner='swiftpress_registered_order_owner'::regrole AND NOT prosecdef
      AND proconfig=ARRAY['search_path=pg_catalog'] AND provolatile='s' AND proparallel='u'
      AND NOT proleakproof AND NOT proretset AND pronargdefaults=1
      AND md5(replace(pg_get_functiondef(oid),chr(13),''))='760b010f4d7307b825823c3510ab43cd')
    OR (SELECT count(*) FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) x
      WHERE p.oid='public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure)<>2
    OR EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) x
      WHERE p.oid='public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure
      AND (x.privilege_type<>'EXECUTE' OR x.is_grantable
        OR x.grantor<>'swiftpress_registered_order_owner'::regrole
        OR x.grantee NOT IN ('swiftpress_registered_order_owner'::regrole,'swiftpress_super_admin_reporting_owner'::regrole)))
    OR (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>41 THEN
    RAISE EXCEPTION 'MR-08 reporting correction requires the inspected security baseline' USING ERRCODE='55000';
  END IF;
  SELECT array_agg(a.attname::text ORDER BY a.attname) INTO v_columns
  FROM pg_attribute a WHERE a.attrelid='public.orders'::regclass AND a.attnum>0 AND NOT a.attisdropped
    AND has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders',a.attname,'SELECT');
  IF v_columns IS DISTINCT FROM v_expected
    AND v_columns IS DISTINCT FROM ARRAY['branch_id','closed_at','created_at','customer_id','guest_session_id',
      'id','order_type','processing_started_at','queue_lane','service_code','status','total_amount']::text[] THEN
    RAISE EXCEPTION 'MR-08 reporting correction encountered unexpected column authority' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM mr08_report_column_before WHERE grantee='swiftpress_super_admin_reporting_owner'::regrole
      AND (privilege_type<>'SELECT' OR is_grantable OR grantor<>'postgres'::regrole)) THEN
    RAISE EXCEPTION 'MR-08 reporting correction encountered unexpected column grants' USING ERRCODE='55000';
  END IF;
END $preflight$;

GRANT SELECT (total_amount) ON public.orders TO swiftpress_super_admin_reporting_owner;

DO $verify$
BEGIN
  IF NOT has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders','total_amount','SELECT')
    OR has_table_privilege('swiftpress_super_admin_reporting_owner','public.orders','SELECT')
    OR EXISTS (SELECT 1 FROM mr08_report_proc_before b JOIN pg_proc p
      ON p.oid=(b.metadata->>'oid')::oid WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
    OR EXISTS ((SELECT metadata FROM mr08_report_policy_before EXCEPT SELECT to_jsonb(p) FROM pg_policy p WHERE polrelid='public.orders'::regclass)
      UNION ALL (SELECT to_jsonb(p) FROM pg_policy p WHERE polrelid='public.orders'::regclass EXCEPT SELECT metadata FROM mr08_report_policy_before))
    OR EXISTS ((SELECT metadata FROM mr08_report_roles_before EXCEPT SELECT to_jsonb(r) FROM pg_roles r)
      UNION ALL (SELECT to_jsonb(r) FROM pg_roles r EXCEPT SELECT metadata FROM mr08_report_roles_before))
    OR EXISTS ((SELECT * FROM mr08_report_members_before EXCEPT SELECT * FROM pg_auth_members)
      UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_report_members_before))
    OR EXISTS (SELECT 1 FROM mr08_report_schema_before b JOIN pg_namespace n ON n.oid='public'::regnamespace WHERE n.nspacl IS DISTINCT FROM b.nspacl)
    OR EXISTS (SELECT 1 FROM mr08_report_table_before b JOIN pg_class c ON c.oid='public.orders'::regclass
      WHERE ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) IS DISTINCT FROM ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity)) THEN
    RAISE EXCEPTION 'MR-08 reporting correction changed protected metadata' USING ERRCODE='55000';
  END IF;
  IF EXISTS (
    WITH after_acl AS (SELECT a.attnum,x.* FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x
      WHERE a.attrelid='public.orders'::regclass AND a.attnum>0 AND NOT a.attisdropped),
    expected_acl AS (SELECT * FROM mr08_report_column_before UNION
      SELECT attnum,'postgres'::regrole::oid,'swiftpress_super_admin_reporting_owner'::regrole::oid,'SELECT'::text,false
      FROM pg_attribute WHERE attrelid='public.orders'::regclass AND attname='total_amount')
    (SELECT * FROM after_acl EXCEPT SELECT * FROM expected_acl)
    UNION ALL (SELECT * FROM expected_acl EXCEPT SELECT * FROM after_acl)
  ) THEN
    RAISE EXCEPTION 'MR-08 reporting correction expanded unexpected column privileges' USING ERRCODE='55000';
  END IF;
END $verify$;
COMMIT;
