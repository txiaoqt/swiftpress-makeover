-- Additive, app-first read contract. Existing protected routines and grants stay intact.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE dashboard_insights_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE dashboard_insights_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE dashboard_insights_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Dashboard insights installer authority requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.get_branch_admin_dashboard_insights(p_start_date date,p_end_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_actor_id uuid; v_branch_id uuid; v_branch record; v_start_at timestamptz; v_end_at timestamptz; v_daily jsonb; v_status jsonb; v_inventory jsonb;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION 'SwiftPress reporting dates are required' USING ERRCODE = '22023';
  END IF;
  IF p_start_date > p_end_date THEN
    RAISE EXCEPTION 'SwiftPress reporting start date must not follow end date' USING ERRCODE = '22023';
  END IF;

  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR v_actor_id IS NULL OR v_branch_id IS NULL
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.name, branch_record.address
  INTO v_branch
  FROM public.profiles AS profile_record
  JOIN public.branches AS branch_record ON branch_record.id = profile_record.branch_id
  WHERE profile_record.id = v_actor_id
    AND profile_record.role = 'branch_admin'::public.user_role
    AND profile_record.is_active = true
    AND profile_record.branch_id = v_branch_id
    AND branch_record.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_start_at := p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end_at := (p_end_date + 1)::timestamp AT TIME ZONE 'Asia/Manila';


  IF p_end_date-p_start_date>30 THEN RAISE EXCEPTION 'Dashboard overview period exceeds 31 days' USING ERRCODE='22023'; END IF;
  WITH order_days AS (
    SELECT timezone('Asia/Manila',created_at)::date activity_date,count(*) orders_received
    FROM public.orders WHERE branch_id=v_branch_id AND created_at>=v_start_at AND created_at<v_end_at GROUP BY 1
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object('date',d.day::date,'orders_received',coalesce(o.orders_received,0)) ORDER BY d.day),'[]'::jsonb)
  INTO v_daily FROM generate_series(p_start_date::timestamp,p_end_date::timestamp,'1 day'::interval) d(day)
  LEFT JOIN order_days o ON o.activity_date=d.day::date;
  SELECT jsonb_build_object('pending',count(*) FILTER(WHERE status='pending'),'confirmed',count(*) FILTER(WHERE status='confirmed'),
    'processing',count(*) FILTER(WHERE status='processing'),'ready_for_claiming',count(*) FILTER(WHERE status='ready_for_claiming'),'completed',count(*) FILTER(WHERE status='completed'))
  INTO v_status FROM public.orders WHERE branch_id=v_branch_id AND closed_at IS NULL;
  SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE stock_status='in_stock'),
    'low_stock',count(*) FILTER(WHERE stock_status='low_stock'),'out_of_stock',count(*) FILTER(WHERE stock_status='out_of_stock'))
  INTO v_inventory FROM public.vw_inventory_status WHERE branch_id=v_branch_id;
  RETURN jsonb_build_object('branch_id',v_branch_id,'start_date',p_start_date,'end_date',p_end_date,'daily_orders',v_daily,'status_counts',v_status,'inventory_counts',v_inventory);
END $f$;
REVOKE ALL ON FUNCTION public.get_branch_admin_dashboard_insights(date,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_dashboard_insights(date,date) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM dashboard_insights_members) UNION ALL (SELECT * FROM dashboard_insights_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM dashboard_insights_schema)
 OR EXISTS(SELECT 1 FROM dashboard_insights_functions old JOIN pg_proc p USING(oid) WHERE old.metadata IS DISTINCT FROM to_jsonb(p))
 THEN RAISE EXCEPTION 'Dashboard insights changed protected authority' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
