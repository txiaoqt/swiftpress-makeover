-- PROVISIONAL / UNAPPLIED. Additive V3 origin projection over MR08's canonical
-- verified-receipt view. Existing V2 report functions/readers are unchanged.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_report_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_report_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $g$ BEGIN IF current_user<>'postgres' OR to_regclass('public.vw_mr08_verified_receipts') IS NULL
 OR to_regprocedure('public.get_completed_manual_file_eligibility(uuid,uuid)') IS NULL
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_registered_order_owner','swiftpress_super_admin_reporting_owner') AND has_schema_privilege(oid,'public','CREATE'))
 OR EXISTS(SELECT 1 FROM mr09_report_members WHERE roleid IN ('swiftpress_registered_order_owner'::regrole,'swiftpress_super_admin_reporting_owner'::regrole) AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Manual report predecessor/authority differs' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
GRANT SELECT(id,origin) ON public.order_submissions TO swiftpress_super_admin_reporting_owner;
CREATE POLICY mr09_reporting_origin_read ON public.order_submissions FOR SELECT TO swiftpress_super_admin_reporting_owner USING(public.is_super_admin() IS TRUE);
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_manual_origin_projection(p_branch uuid,p_start date,p_end date) RETURNS jsonb
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
 WITH scoped AS (
  SELECT r.*,s.origin FROM public.vw_mr08_verified_receipts r LEFT JOIN public.order_submissions s ON s.id=r.submission_id
  WHERE (p_branch IS NULL OR r.branch_id=p_branch) AND r.activity_date BETWEEN p_start AND p_end
 ), origins AS (
  SELECT coalesce(origin,'unresolved') origin,order_type,method,category,count(*) receipt_count,sum(amount) amount
  FROM scoped GROUP BY origin,order_type,method,category
 ) SELECT jsonb_build_object('version',3,'financial_contract_version',2,'branch_id',p_branch,'start_date',p_start,'end_date',p_end,
  'origin_receipts',coalesce((SELECT jsonb_agg(to_jsonb(o) ORDER BY origin,order_type,method,category) FROM origins o),'[]'::jsonb),
  'financial_reconciliation',public.swiftpress_mr08_receipt_reconciliation(p_branch,p_start,p_end))
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_manual_origin_projection(uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_origin_projection(uuid,date,date) TO swiftpress_super_admin_reporting_owner;
CREATE FUNCTION public.get_branch_admin_order_origin_report(p_start_date date,p_end_date date) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid:=public.current_branch_id();
BEGIN
 IF b IS NULL OR public.current_profile_id() IS NULL OR public.is_branch_admin_for(b) IS NOT TRUE
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=b AND is_active IS TRUE) THEN RAISE EXCEPTION 'Active assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date<p_start_date OR p_end_date-p_start_date>366 THEN RAISE EXCEPTION 'Bounded reporting period required' USING ERRCODE='22023'; END IF;
 RETURN public.swiftpress_manual_origin_projection(b,p_start_date,p_end_date);
END $f$;
REVOKE ALL ON FUNCTION public.get_branch_admin_order_origin_report(date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_order_origin_report(date,date) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_reporting_owner;
CREATE FUNCTION public.get_super_admin_order_origin_report(p_branch_id uuid,p_start_date date,p_end_date date) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF public.is_super_admin() IS NOT TRUE OR public.current_profile_id() IS NULL THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date<p_start_date OR p_end_date-p_start_date>366 THEN RAISE EXCEPTION 'Bounded reporting period required' USING ERRCODE='22023'; END IF;
 RETURN public.swiftpress_manual_origin_projection(p_branch_id,p_start_date,p_end_date);
END $f$;
REVOKE ALL ON FUNCTION public.get_super_admin_order_origin_report(uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_order_origin_report(uuid,date,date) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner FROM postgres GRANTED BY postgres;
DO $v$ BEGIN IF EXISTS((SELECT * FROM mr09_report_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_report_members))
 OR EXISTS(SELECT nspacl FROM mr09_report_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') THEN RAISE EXCEPTION 'Manual reporting authority restoration failed' USING ERRCODE='55000'; END IF; END $v$;
NOTIFY pgrst,'reload schema';
COMMIT;
