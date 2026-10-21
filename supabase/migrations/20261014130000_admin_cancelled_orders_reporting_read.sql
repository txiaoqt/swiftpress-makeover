-- Local additive history reader. Requires 20261014120000; application first.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE history_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE history_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE history_policies ON COMMIT DROP AS SELECT to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE history_tables ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace;
CREATE TEMP TABLE history_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE history_columns ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid IN(SELECT oid FROM history_tables);
DO $guard$ BEGIN
 -- AR-02: canonical 96273b5 stored prosrc/authority, grounded in verified AR-01 catalog capture.
 -- Include only the three report/list prerequisites and four directly invoked authorization helpers.
 IF EXISTS(SELECT 1 FROM (VALUES
   ('public.get_branch_admin_orders(text,text,text,text,integer)','swiftpress_registered_order_owner','plpgsql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'021d2c78051b7a8cc7db3494b4606d87',ARRAY['authenticated=X/swiftpress_registered_order_owner','swiftpress_registered_order_owner=X/swiftpress_registered_order_owner']::text[]),
   ('public.get_branch_admin_reports(date,date)','swiftpress_registered_order_owner','plpgsql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'aaa263005e9de1a0d5a15b29003776bd',ARRAY['authenticated=X/swiftpress_registered_order_owner','swiftpress_registered_order_owner=X/swiftpress_registered_order_owner']::text[]),
   ('public.get_super_admin_reports(uuid,date,date)','swiftpress_super_admin_reporting_owner','plpgsql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'f43e2d9779748166941c732bddacc728',ARRAY['authenticated=X/swiftpress_super_admin_reporting_owner','swiftpress_super_admin_reporting_owner=X/swiftpress_super_admin_reporting_owner']::text[]),
   ('public.current_user_role()','swiftpress_function_owner','sql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'b1b1456da06dd15532815b94b4467cf5',ARRAY['authenticated=X/swiftpress_function_owner','swiftpress_customer_configuration_owner=X/swiftpress_function_owner','swiftpress_file_analysis_owner=X/swiftpress_function_owner','swiftpress_function_owner=X/swiftpress_function_owner','swiftpress_inventory_finishing_owner=X/swiftpress_function_owner','swiftpress_notification_owner=X/swiftpress_function_owner','swiftpress_registered_order_owner=X/swiftpress_function_owner','swiftpress_secure_file_authorization_owner=X/swiftpress_function_owner','swiftpress_super_admin_branch_owner=X/swiftpress_function_owner','swiftpress_super_admin_configuration_owner=X/swiftpress_function_owner','swiftpress_super_admin_inventory_owner=X/swiftpress_function_owner','swiftpress_super_admin_reporting_owner=X/swiftpress_function_owner','swiftpress_super_admin_staff_owner=X/swiftpress_function_owner']::text[]),
   ('public.current_profile_id()','swiftpress_function_owner','sql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'5b4e37e39b67e6518223e19cc8ba256e',ARRAY['authenticated=X/swiftpress_function_owner','swiftpress_customer_configuration_owner=X/swiftpress_function_owner','swiftpress_file_analysis_owner=X/swiftpress_function_owner','swiftpress_function_owner=X/swiftpress_function_owner','swiftpress_inventory_finishing_owner=X/swiftpress_function_owner','swiftpress_notification_owner=X/swiftpress_function_owner','swiftpress_registered_order_owner=X/swiftpress_function_owner','swiftpress_secure_file_authorization_owner=X/swiftpress_function_owner','swiftpress_super_admin_branch_owner=X/swiftpress_function_owner','swiftpress_super_admin_configuration_owner=X/swiftpress_function_owner','swiftpress_super_admin_inventory_owner=X/swiftpress_function_owner','swiftpress_super_admin_reporting_owner=X/swiftpress_function_owner','swiftpress_super_admin_staff_owner=X/swiftpress_function_owner']::text[]),
   ('public.current_branch_id()','swiftpress_function_owner','sql','f','s',true,ARRAY['search_path=pg_catalog']::text[],'dc657313631e15241af461a34d9b3532',ARRAY['authenticated=X/swiftpress_function_owner','swiftpress_function_owner=X/swiftpress_function_owner','swiftpress_inventory_finishing_owner=X/swiftpress_function_owner','swiftpress_notification_owner=X/swiftpress_function_owner','swiftpress_registered_order_owner=X/swiftpress_function_owner','swiftpress_secure_file_authorization_owner=X/swiftpress_function_owner','swiftpress_super_admin_reporting_owner=X/swiftpress_function_owner']::text[]),
   ('public.is_branch_admin_for(uuid)','swiftpress_function_owner','sql','f','s',false,ARRAY['search_path=pg_catalog']::text[],'3d381507d6aa26ce88f2802d949851bf',ARRAY['authenticated=X/swiftpress_function_owner','swiftpress_function_owner=X/swiftpress_function_owner','swiftpress_inventory_finishing_owner=X/swiftpress_function_owner','swiftpress_registered_order_owner=X/swiftpress_function_owner','swiftpress_secure_file_authorization_owner=X/swiftpress_function_owner','swiftpress_super_admin_reporting_owner=X/swiftpress_function_owner']::text[])
 ) AS expected(signature,owner_name,language_name,function_kind,volatility,security_definer,search_path,source_md5,execution_acl)
 LEFT JOIN pg_catalog.pg_proc p ON p.oid=pg_catalog.to_regprocedure(expected.signature)
 LEFT JOIN pg_catalog.pg_language l ON l.oid=p.prolang
 WHERE p.oid IS NULL
   OR p.proowner IS DISTINCT FROM pg_catalog.to_regrole(expected.owner_name)
   OR l.lanname::text IS DISTINCT FROM expected.language_name
   OR p.prokind::text IS DISTINCT FROM expected.function_kind
   OR p.provolatile::text IS DISTINCT FROM expected.volatility
   OR p.prosecdef IS DISTINCT FROM expected.security_definer
   OR p.proconfig IS DISTINCT FROM expected.search_path
   OR pg_catalog.md5(pg_catalog.replace(p.prosrc,pg_catalog.chr(13),'')) IS DISTINCT FROM expected.source_md5
   OR ARRAY(SELECT acl::text FROM pg_catalog.unnest(p.proacl) AS grants(acl)
     ORDER BY acl::text COLLATE "C") IS DISTINCT FROM expected.execution_acl) THEN
 RAISE EXCEPTION 'Unexpected protected cancellation reporting dependency' USING ERRCODE='55000'; END IF;
 IF to_regprocedure('public.get_admin_cancelled_orders_report(uuid,date,date)') IS NOT NULL
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_registered_order_owner'
   AND NOT(rolcanlogin OR rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>41 THEN
 RAISE EXCEPTION 'Unexpected cancellation reporting prerequisite or authority' USING ERRCODE='55000'; END IF;
END $guard$;
-- Preserve existing ADMIN-only membership; remove only the temporary SET membership.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.get_admin_cancelled_orders_report(p_branch_id uuid,p_start_date date,p_end_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
 v_role public.user_role; v_branch uuid; v_start timestamptz; v_end timestamptz;
 v_count bigint; v_rows jsonb;
BEGIN
 v_role:=public.current_user_role();
 IF v_role='branch_admin'::public.user_role THEN
   v_branch:=public.current_branch_id();
   IF p_branch_id IS NULL OR p_branch_id IS DISTINCT FROM v_branch
     OR NOT public.is_branch_admin_for(v_branch)
     OR NOT EXISTS(SELECT 1 FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id
       WHERE p.id=public.current_profile_id() AND p.is_active AND p.role=v_role
       AND p.branch_id=v_branch AND b.is_active) THEN
     RAISE EXCEPTION 'Active assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 ELSIF v_role='super_admin'::public.user_role THEN
   IF NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=public.current_profile_id() AND p.is_active AND p.role=v_role) THEN
     RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
   v_branch:=p_branch_id;
   IF v_branch IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch) THEN
     RAISE EXCEPTION 'Branch does not exist' USING ERRCODE='P0002'; END IF;
 ELSE RAISE EXCEPTION 'Active administrator required' USING ERRCODE='42501'; END IF;
 IF p_start_date IS NULL OR p_end_date IS NULL OR p_start_date>p_end_date THEN
   RAISE EXCEPTION 'Valid inclusive reporting dates required' USING ERRCODE='22023'; END IF;
 v_start:=p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
 v_end:=(p_end_date+1)::timestamp AT TIME ZONE 'Asia/Manila';
 SELECT count(*) INTO v_count FROM public.orders o
 WHERE o.closed_at>=v_start AND o.closed_at<v_end AND (v_branch IS NULL OR o.branch_id=v_branch);
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'order_id',o.id,'order_reference',o.order_reference,'customer_display_name',o.customer_display_name_snapshot,
   'closed_at',o.closed_at,'closure_reason',o.closure_reason,'branch_id',o.branch_id,'branch_name',b.name)
   ORDER BY o.closed_at DESC,o.id ASC),'[]'::jsonb) INTO v_rows
 FROM (SELECT id,order_reference,customer_display_name_snapshot,closed_at,closure_reason,branch_id
   FROM public.orders WHERE closed_at>=v_start AND closed_at<v_end AND (v_branch IS NULL OR branch_id=v_branch)
   ORDER BY closed_at DESC,id ASC LIMIT 10) o JOIN public.branches b ON b.id=o.branch_id;
 RETURN jsonb_build_object('cancellation_history_version',1,'branch_id',v_branch,'start_date',p_start_date,
   'end_date',p_end_date,'total_count',v_count,'items',v_rows);
END $function$;
REVOKE ALL ON FUNCTION public.get_admin_cancelled_orders_report(uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_admin_cancelled_orders_report(uuid,date,date) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM history_members EXCEPT SELECT * FROM pg_auth_members) UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM history_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM history_schema)
 OR EXISTS((SELECT metadata FROM history_policies EXCEPT SELECT to_jsonb(p) FROM pg_policy p) UNION ALL(SELECT to_jsonb(p) FROM pg_policy p EXCEPT SELECT metadata FROM history_policies))
 OR EXISTS(SELECT 1 FROM history_tables b JOIN pg_class c USING(oid) WHERE ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM history_columns b JOIN pg_attribute a ON a.attrelid=b.attrelid AND a.attnum=b.attnum WHERE a.attacl IS DISTINCT FROM b.attacl)
 OR EXISTS(SELECT 1 FROM history_functions b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p))
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_admin_cancelled_orders_report(uuid,date,date)'::regprocedure AND proowner='swiftpress_registered_order_owner'::regrole AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'])
 OR (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>41
 OR has_function_privilege('anon','public.get_admin_cancelled_orders_report(uuid,date,date)','EXECUTE')
 OR has_function_privilege('service_role','public.get_admin_cancelled_orders_report(uuid,date,date)','EXECUTE') THEN
 RAISE EXCEPTION 'Cancellation history changed protected authority' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
