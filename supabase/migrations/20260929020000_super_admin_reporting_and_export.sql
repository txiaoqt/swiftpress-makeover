BEGIN;

DO $guard$
DECLARE r pg_catalog.pg_roles%ROWTYPE;
BEGIN
  IF (SELECT count(*) FROM pg_catalog.pg_class WHERE relnamespace='public'::pg_catalog.regnamespace AND relkind='r') <> 40 THEN
    RAISE EXCEPTION 'SA-5 requires exactly 40 public tables' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES ('vw_daily_sales'),('vw_service_performance'),('vw_inventory_status'),
    ('vw_inventory_movement'),('vw_tarpaulin_production'),('vw_queue_performance')) v(name)
    LEFT JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass('public.'||v.name)
    WHERE c.oid IS NULL OR c.relkind<>'v' OR pg_catalog.pg_get_userbyid(c.relowner)<>'swiftpress_registered_order_owner') THEN
    RAISE EXCEPTION 'SA-5 reporting view prerequisite changed' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc WHERE oid=pg_catalog.to_regprocedure('public.get_branch_admin_reports(date,date)')
    AND pg_catalog.pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND pronargs=2
    AND prorettype='jsonb'::pg_catalog.regtype AND prosecdef AND provolatile='s'
    AND proconfig=ARRAY['search_path=pg_catalog']::text[]) THEN
    RAISE EXCEPTION 'SA-5 Branch Admin reporting prerequisite changed' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES ('orders'),('queue_entries')) t(name)
    LEFT JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass('public.'||t.name)
    WHERE c.oid IS NULL OR NOT c.relrowsecurity)
    OR EXISTS (SELECT 1 FROM (VALUES ('branches'),('payments'),('release_records'),('inventory_transactions'),('profiles')) t(name)
      WHERE pg_catalog.to_regclass('public.'||t.name) IS NULL)
    OR pg_catalog.to_regprocedure('public.current_user_role()') IS NULL
    OR pg_catalog.to_regprocedure('public.is_super_admin()') IS NULL THEN
    RAISE EXCEPTION 'SA-5 security or source prerequisite changed' USING ERRCODE='55000';
  END IF;
  SELECT * INTO r FROM pg_catalog.pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner';
  IF NOT FOUND THEN
    CREATE ROLE swiftpress_super_admin_reporting_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  ELSIF r.rolcanlogin OR r.rolinherit OR r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolbypassrls THEN
    RAISE EXCEPTION 'Unsafe SA-5 owner' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m WHERE m.member='swiftpress_super_admin_reporting_owner'::pg_catalog.regrole
    OR (m.roleid='swiftpress_super_admin_reporting_owner'::pg_catalog.regrole AND
      (m.member<>'postgres'::pg_catalog.regrole OR m.inherit_option OR m.set_option))) THEN
    RAISE EXCEPTION 'Unexpected SA-5 owner membership' USING ERRCODE='55000';
  END IF;
END $guard$;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE VIEW public.vw_branch_performance AS
WITH events AS (
  SELECT o.branch_id, pg_catalog.timezone('Asia/Manila',o.created_at)::date activity_date,
    1::bigint orders_received, 0::bigint confirmed_orders, 0::bigint completed_orders,
    CASE WHEN o.order_type='registered' THEN 1 ELSE 0 END::bigint registered_orders,
    CASE WHEN o.order_type='walk_in' THEN 1 ELSE 0 END::bigint walk_in_orders,
    0::bigint successful_payments, 0::numeric collected_revenue,
    0::numeric cash_revenue, 0::numeric gcash_counter_revenue, 0::numeric gcash_online_revenue,
    0::numeric registered_revenue, 0::numeric walk_in_revenue,
    0::bigint released_orders, 0::bigint inventory_transaction_count
  FROM public.orders o
  UNION ALL SELECT o.branch_id, pg_catalog.timezone('Asia/Manila',o.confirmed_at)::date,
    0,1,0,0,0,0,0,0,0,0,0,0,0,0 FROM public.orders o WHERE o.confirmed_at IS NOT NULL
  UNION ALL SELECT o.branch_id, pg_catalog.timezone('Asia/Manila',o.completed_at)::date,
    0,0,1,0,0,0,0,0,0,0,0,0,0,0 FROM public.orders o WHERE o.completed_at IS NOT NULL
  UNION ALL SELECT p.branch_id, pg_catalog.timezone('Asia/Manila',p.paid_at)::date,
    0,0,0,0,0,1,p.amount,
    CASE WHEN p.method='cash' THEN p.amount ELSE 0 END,
    CASE WHEN p.method='gcash_counter' THEN p.amount ELSE 0 END,
    CASE WHEN p.method='gcash_online' THEN p.amount ELSE 0 END,
    CASE WHEN o.order_type='registered' THEN p.amount ELSE 0 END,
    CASE WHEN o.order_type='walk_in' THEN p.amount ELSE 0 END,0,0
  FROM public.payments p JOIN public.orders o ON o.id=p.order_id OR (p.order_id IS NULL AND o.submission_id=p.submission_id)
  WHERE p.status='successful' AND p.paid_at IS NOT NULL
  UNION ALL SELECT r.branch_id,pg_catalog.timezone('Asia/Manila',r.occurred_at)::date,
    0,0,0,0,0,0,0,0,0,0,0,0,1,0 FROM public.release_records r WHERE r.action_type='order_released'
  UNION ALL SELECT t.branch_id,pg_catalog.timezone('Asia/Manila',t.created_at)::date,
    0,0,0,0,0,0,0,0,0,0,0,0,0,1 FROM public.inventory_transactions t
)
SELECT branch_id,activity_date,
  pg_catalog.sum(orders_received)::bigint orders_received,pg_catalog.sum(confirmed_orders)::bigint confirmed_orders,
  pg_catalog.sum(completed_orders)::bigint completed_orders,pg_catalog.sum(registered_orders)::bigint registered_orders,
  pg_catalog.sum(walk_in_orders)::bigint walk_in_orders,pg_catalog.sum(successful_payments)::bigint successful_payments,
  pg_catalog.sum(collected_revenue)::numeric(14,2) collected_revenue,
  pg_catalog.sum(cash_revenue)::numeric(14,2) cash_revenue,
  pg_catalog.sum(gcash_counter_revenue)::numeric(14,2) gcash_counter_revenue,
  pg_catalog.sum(gcash_online_revenue)::numeric(14,2) gcash_online_revenue,
  pg_catalog.sum(registered_revenue)::numeric(14,2) registered_revenue,
  pg_catalog.sum(walk_in_revenue)::numeric(14,2) walk_in_revenue,
  pg_catalog.sum(released_orders)::bigint released_orders,
  pg_catalog.sum(inventory_transaction_count)::bigint inventory_transaction_count
FROM events GROUP BY branch_id,activity_date;

CREATE VIEW public.vw_customer_activity AS
WITH events AS (
  SELECT o.branch_id,o.customer_id,pg_catalog.timezone('Asia/Manila',o.created_at)::date activity_date,
    1::bigint orders_received,0::bigint successful_payments,0::numeric collected_revenue,o.created_at activity_at,
    o.customer_display_name_snapshot snapshot_name
  FROM public.orders o WHERE o.order_type='registered' AND o.customer_id IS NOT NULL
  UNION ALL
  SELECT p.branch_id,o.customer_id,pg_catalog.timezone('Asia/Manila',p.paid_at)::date,
    0,1,p.amount,p.paid_at,o.customer_display_name_snapshot
  FROM public.payments p JOIN public.orders o ON o.id=p.order_id OR (p.order_id IS NULL AND o.submission_id=p.submission_id)
  WHERE p.status='successful' AND p.paid_at IS NOT NULL AND o.order_type='registered' AND o.customer_id IS NOT NULL
)
SELECT e.branch_id,e.customer_id,COALESCE(NULLIF(pg_catalog.btrim(p.full_name),''),pg_catalog.max(e.snapshot_name)) customer_display_name,
  e.activity_date,pg_catalog.sum(e.orders_received)::bigint orders_received,
  pg_catalog.sum(e.successful_payments)::bigint successful_payments,
  pg_catalog.sum(e.collected_revenue)::numeric(14,2) collected_revenue,
  pg_catalog.max(e.activity_at) last_activity_at
FROM events e JOIN public.profiles p ON p.id=e.customer_id
GROUP BY e.branch_id,e.customer_id,p.full_name,e.activity_date;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE ALL ON public.vw_branch_performance,public.vw_customer_activity FROM PUBLIC,anon,authenticated,service_role;

GRANT USAGE ON SCHEMA public TO swiftpress_super_admin_reporting_owner;
GRANT USAGE ON TYPE public.user_role,public.order_status,public.queue_lane TO swiftpress_super_admin_reporting_owner;
GRANT SELECT ON public.vw_daily_sales,public.vw_service_performance,public.vw_branch_performance,
  public.vw_inventory_status,public.vw_inventory_movement,public.vw_tarpaulin_production,
  public.vw_customer_activity,public.vw_queue_performance TO swiftpress_super_admin_reporting_owner;
GRANT SELECT (id,name,address,is_active) ON public.branches TO swiftpress_super_admin_reporting_owner;
GRANT SELECT (branch_id,status,created_at) ON public.orders TO swiftpress_super_admin_reporting_owner;
GRANT SELECT (branch_id,queue_lane,removed_at) ON public.queue_entries TO swiftpress_super_admin_reporting_owner;
GRANT EXECUTE ON FUNCTION public.current_user_role(),public.is_super_admin() TO swiftpress_super_admin_reporting_owner;
CREATE POLICY orders_sa5_reporting_select ON public.orders FOR SELECT TO swiftpress_super_admin_reporting_owner USING (public.is_super_admin());
CREATE POLICY queue_entries_sa5_reporting_select ON public.queue_entries FOR SELECT TO swiftpress_super_admin_reporting_owner USING (public.is_super_admin());

GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_reporting_owner;
GRANT swiftpress_super_admin_reporting_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_super_admin_reporting_owner;

CREATE FUNCTION public.get_super_admin_reports(p_branch_id uuid,p_start_date date,p_end_date date) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  v_scope text; v_name text; v_branch_count bigint; v_active_branch_count bigint;
  v_current jsonb; v_peak integer; v_branch_rows jsonb; v_totals record;
  v_customers jsonb; v_unique bigint; v_status jsonb; v_daily jsonb; v_services jsonb;
  v_inventory jsonb; v_movement jsonb; v_queue jsonb; v_tarpaulin jsonb;
  v_start timestamptz; v_end timestamptz;
BEGIN
  IF NOT public.is_super_admin() OR public.current_user_role() IS DISTINCT FROM 'super_admin'::public.user_role THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_start_date>p_end_date THEN
    RAISE EXCEPTION 'Valid inclusive reporting dates required' USING ERRCODE='22023';
  END IF;
  IF p_branch_id IS NOT NULL THEN
    SELECT name INTO v_name FROM public.branches WHERE id=p_branch_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Branch does not exist' USING ERRCODE='P0002'; END IF;
  END IF;
  v_scope:=CASE WHEN p_branch_id IS NULL THEN 'all_branches' ELSE 'branch' END;
  v_start:=p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end:=(p_end_date+1)::timestamp AT TIME ZONE 'Asia/Manila';
  SELECT count(*),count(*) FILTER (WHERE is_active) INTO v_branch_count,v_active_branch_count FROM public.branches WHERE p_branch_id IS NULL OR id=p_branch_id;

  SELECT pg_catalog.jsonb_build_object('pending',count(*) FILTER (WHERE status='pending'),
    'confirmed',count(*) FILTER (WHERE status='confirmed'),'processing',count(*) FILTER (WHERE status='processing'),
    'ready_for_claiming',count(*) FILTER (WHERE status='ready_for_claiming'),'completed',count(*) FILTER (WHERE status='completed')),
    count(*) FILTER (WHERE status<>'completed')
  INTO v_status,v_active_branch_count FROM public.orders WHERE p_branch_id IS NULL OR branch_id=p_branch_id;
  SELECT ordering_hour INTO v_peak FROM (SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila',created_at))::integer ordering_hour,
    count(*) n FROM public.orders WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND created_at>=v_start AND created_at<v_end GROUP BY ordering_hour ORDER BY n DESC,ordering_hour LIMIT 1) h;

  SELECT COALESCE(sum(orders_received),0)::bigint orders_received,COALESCE(sum(confirmed_orders),0)::bigint confirmed_orders,
    COALESCE(sum(completed_orders),0)::bigint completed_orders,COALESCE(sum(registered_orders),0)::bigint registered_orders,
    COALESCE(sum(walk_in_orders),0)::bigint walk_in_orders,COALESCE(sum(successful_payments),0)::bigint successful_payments,
    COALESCE(sum(collected_revenue),0)::numeric(14,2) collected_revenue,
    COALESCE(sum(cash_revenue),0)::numeric(14,2) cash_revenue,
    COALESCE(sum(gcash_counter_revenue),0)::numeric(14,2) gcash_counter_revenue,
    COALESCE(sum(gcash_online_revenue),0)::numeric(14,2) gcash_online_revenue,
    COALESCE(sum(registered_revenue),0)::numeric(14,2) registered_revenue,
    COALESCE(sum(walk_in_revenue),0)::numeric(14,2) walk_in_revenue,
    COALESCE(sum(released_orders),0)::bigint released_orders
  INTO v_totals FROM public.vw_branch_performance WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',b.id,'branch_name',b.name,
    'branch_is_active',b.is_active,'orders_received',COALESCE(x.orders_received,0),
    'confirmed_orders',COALESCE(x.confirmed_orders,0),'completed_orders',COALESCE(x.completed_orders,0),
    'registered_orders',COALESCE(x.registered_orders,0),'walk_in_orders',COALESCE(x.walk_in_orders,0),
    'successful_payments',COALESCE(x.successful_payments,0),'collected_revenue',COALESCE(x.collected_revenue,0),
    'average_order_value',CASE WHEN COALESCE(x.successful_payments,0)=0 THEN 0 ELSE pg_catalog.round(x.collected_revenue/x.successful_payments,2) END,
    'released_orders',COALESCE(x.released_orders,0),'inventory_transaction_count',COALESCE(x.inventory_transaction_count,0),
    'active_orders',(SELECT count(*) FROM public.orders o WHERE o.branch_id=b.id AND o.status<>'completed'),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries q WHERE q.branch_id=b.id AND q.queue_lane='standard' AND q.removed_at IS NULL),
    'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='low_stock'),
    'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='out_of_stock'))
    ORDER BY pg_catalog.lower(b.name),b.id),'[]'::jsonb) INTO v_branch_rows
  FROM public.branches b LEFT JOIN (SELECT branch_id,sum(orders_received) orders_received,sum(confirmed_orders) confirmed_orders,
    sum(completed_orders) completed_orders,sum(registered_orders) registered_orders,sum(walk_in_orders) walk_in_orders,
    sum(successful_payments) successful_payments,sum(collected_revenue) collected_revenue,sum(released_orders) released_orders,
    sum(inventory_transaction_count) inventory_transaction_count FROM public.vw_branch_performance
    WHERE activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) x ON x.branch_id=b.id
  WHERE p_branch_id IS NULL OR b.id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',c.branch_id,'branch_name',b.name,
    'customer_id',c.customer_id,'customer_display_name',c.customer_display_name,
    'orders_received',c.orders_received,'successful_payments',c.successful_payments,
    'collected_revenue',c.collected_revenue,'last_activity_at',c.last_activity_at)
    ORDER BY pg_catalog.lower(c.customer_display_name),c.customer_id,c.branch_id),'[]'::jsonb),
    count(DISTINCT c.customer_id) INTO v_customers,v_unique
  FROM (SELECT branch_id,customer_id,customer_display_name,sum(orders_received)::bigint orders_received,
    sum(successful_payments)::bigint successful_payments,sum(collected_revenue)::numeric(14,2) collected_revenue,
    max(last_activity_at) last_activity_at FROM public.vw_customer_activity
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,customer_id,customer_display_name) c JOIN public.branches b ON b.id=c.branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('date',d.day::date,
    'orders_received',COALESCE(s.orders_received,0),'successful_payments',COALESCE(s.successful_payments,0),
    'collected_revenue',COALESCE(s.collected_revenue,0)) ORDER BY d.day),'[]'::jsonb) INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp,p_end_date::timestamp,'1 day'::interval) d(day)
  LEFT JOIN (SELECT activity_date,sum(orders_received) orders_received,sum(successful_payments) successful_payments,
    sum(collected_revenue) collected_revenue FROM public.vw_daily_sales
    WHERE p_branch_id IS NULL OR branch_id=p_branch_id GROUP BY activity_date) s ON s.activity_date=d.day::date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('service_code',z.service_code,
    'service_display_name',z.service_display_name,'orders_received',z.orders_received,
    'percentage_of_orders',CASE WHEN v_totals.orders_received=0 THEN 0 ELSE pg_catalog.round(z.orders_received*100.0/v_totals.orders_received,2) END,
    'completed_orders',z.completed_orders,'successful_payments',z.successful_payments,
    'collected_revenue',z.collected_revenue,'average_order_value',CASE WHEN z.successful_payments=0 THEN 0 ELSE pg_catalog.round(z.collected_revenue/z.successful_payments,2) END,
    'output_quantity',z.output_quantity,'output_unit',z.output_unit) ORDER BY z.sort_order),'[]'::jsonb) INTO v_services
  FROM (SELECT codes.service_code,codes.service_display_name,codes.sort_order,
    COALESCE(sum(s.orders_received),0)::bigint orders_received,COALESCE(sum(s.completed_orders),0)::bigint completed_orders,
    COALESCE(sum(s.successful_payments),0)::bigint successful_payments,COALESCE(sum(s.collected_revenue),0)::numeric(14,2) collected_revenue,
    CASE WHEN count(*) FILTER (WHERE s.orders_received>0 AND s.output_quantity IS NULL)>0 THEN NULL
      ELSE COALESCE(sum(s.output_quantity),0)::numeric(16,2) END output_quantity,codes.output_unit
    FROM (VALUES ('bw_print','B&W Print',1,'pages'),('colored_print','Colored Print',2,'pages'),
      ('book_binding','Book Binding',3,'binding jobs'),('photo_print','Photo Print',4,'pieces'),
      ('tarpaulin_printing','Tarpaulin Printing',5,'pieces')) codes(service_code,service_display_name,sort_order,output_unit)
    LEFT JOIN public.vw_service_performance s ON s.service_code=codes.service_code
      AND (p_branch_id IS NULL OR s.branch_id=p_branch_id) AND s.activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY codes.service_code,codes.service_display_name,codes.sort_order,codes.output_unit) z;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',i.branch_id,'branch_name',b.name,
    'item_code',i.item_code,'item_display_name',i.item_display_name,'category',i.category,'base_unit',i.base_unit,
    'reporting_unit',i.reporting_unit,'units_per_reporting_unit',i.units_per_reporting_unit,
    'quantity_on_hand',i.quantity_on_hand,'minimum_threshold',i.minimum_threshold,'stock_status',i.stock_status)
    ORDER BY pg_catalog.lower(b.name),i.item_display_name,i.item_code),'[]'::jsonb) INTO v_inventory
  FROM public.vw_inventory_status i JOIN public.branches b ON b.id=i.branch_id WHERE p_branch_id IS NULL OR i.branch_id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',m.branch_id,'branch_name',b.name,
    'item_code',m.item_code,'item_display_name',m.item_display_name,'category',m.category,'base_unit',m.base_unit,
    'reporting_unit',m.reporting_unit,'units_per_reporting_unit',m.units_per_reporting_unit,
    'manual_restock',m.manual_restock,'manual_adjustment',m.manual_adjustment,'automatic_consumption',m.automatic_consumption,
    'consumption_in_reporting_unit',CASE WHEN m.reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(m.automatic_consumption/m.units_per_reporting_unit,4) END,
    'net_movement',m.net_movement,'transaction_count',m.transaction_count)
    ORDER BY pg_catalog.lower(b.name),m.item_display_name,m.item_code),'[]'::jsonb) INTO v_movement
  FROM (SELECT branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit,
    sum(manual_restock)::numeric(14,4) manual_restock,sum(manual_adjustment)::numeric(14,4) manual_adjustment,
    sum(automatic_consumption)::numeric(14,4) automatic_consumption,sum(net_movement)::numeric(14,4) net_movement,
    sum(transaction_count)::bigint transaction_count FROM public.vw_inventory_movement
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit) m
  JOIN public.branches b ON b.id=m.branch_id;

  SELECT pg_catalog.jsonb_build_object('queue_entries',COALESCE(sum(q.queue_entries),0),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e WHERE e.queue_lane='standard'
      AND e.removed_at IS NULL AND (p_branch_id IS NULL OR e.branch_id=p_branch_id)),
    'average_queue_wait_seconds',CASE WHEN COALESCE(sum(q.queue_wait_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.queue_wait_total_seconds)/sum(q.queue_wait_sample_count),2) END,
    'longest_queue_wait_seconds',max(q.longest_queue_wait_seconds),
    'average_job_duration_seconds',CASE WHEN COALESCE(sum(q.job_duration_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.job_duration_total_seconds)/sum(q.job_duration_sample_count),2) END,
    'average_confirmation_to_ready_seconds',CASE WHEN COALESCE(sum(q.turnaround_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.turnaround_total_seconds)/sum(q.turnaround_sample_count),2) END,
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,'branch_name',b.name,
      'queue_entries',z.queue_entries,'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e
        WHERE e.branch_id=z.branch_id AND e.queue_lane='standard' AND e.removed_at IS NULL),
      'average_queue_wait_seconds',CASE WHEN z.wait_samples=0 THEN NULL ELSE pg_catalog.round(z.wait_total/z.wait_samples,2) END,
      'longest_queue_wait_seconds',z.longest_wait,
      'average_job_duration_seconds',CASE WHEN z.job_samples=0 THEN NULL ELSE pg_catalog.round(z.job_total/z.job_samples,2) END,
      'average_confirmation_to_ready_seconds',CASE WHEN z.turn_samples=0 THEN NULL ELSE pg_catalog.round(z.turn_total/z.turn_samples,2) END)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(queue_entries) queue_entries,
      sum(queue_wait_sample_count) wait_samples,sum(queue_wait_total_seconds) wait_total,max(longest_queue_wait_seconds) longest_wait,
      sum(job_duration_sample_count) job_samples,sum(job_duration_total_seconds) job_total,
      sum(turnaround_sample_count) turn_samples,sum(turnaround_total_seconds) turn_total FROM public.vw_queue_performance
      WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_queue
  FROM public.vw_queue_performance q WHERE (p_branch_id IS NULL OR q.branch_id=p_branch_id)
    AND q.activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object('orders_received',COALESCE(sum(t.orders_received),0),
    'completed_orders',COALESCE(sum(t.completed_orders),0),'pieces_received',COALESCE(sum(t.pieces_received),0),
    'square_feet_received',COALESCE(sum(t.square_feet_received),0),
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,
      'branch_name',b.name,'orders_received',z.orders_received,'completed_orders',z.completed_orders,
      'pieces_received',z.pieces_received,'square_feet_received',z.square_feet_received)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(orders_received) orders_received,
      sum(completed_orders) completed_orders,sum(pieces_received) pieces_received,sum(square_feet_received) square_feet_received
      FROM public.vw_tarpaulin_production WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
      AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_tarpaulin
  FROM public.vw_tarpaulin_production t WHERE (p_branch_id IS NULL OR t.branch_id=p_branch_id)
    AND t.activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'report',pg_catalog.jsonb_build_object('scope',v_scope,'selected_branch_id',p_branch_id,
      'selected_branch_name',v_name,'start_date',p_start_date,'end_date',p_end_date,
      'generated_at',pg_catalog.statement_timestamp(),'currency','PHP'),
    'branches',(SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',id,'name',name,
      'address',address,'is_active',is_active) ORDER BY pg_catalog.lower(name),id),'[]'::jsonb) FROM public.branches),
    'kpis',pg_catalog.jsonb_build_object('branch_count',v_branch_count,
      'active_branch_count',(SELECT count(*) FROM public.branches WHERE is_active AND (p_branch_id IS NULL OR id=p_branch_id)),
      'orders_received',v_totals.orders_received,'confirmed_orders',v_totals.confirmed_orders,
      'completed_orders',v_totals.completed_orders,'collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',CASE WHEN v_totals.successful_payments=0 THEN 0 ELSE pg_catalog.round(v_totals.collected_revenue/v_totals.successful_payments,2) END,
      'registered_orders',v_totals.registered_orders,'walk_in_orders',v_totals.walk_in_orders,
      'unique_registered_customers',v_unique,'walk_in_customer_visits',v_totals.walk_in_orders,
      'total_customers_served',v_unique+v_totals.walk_in_orders,'released_orders',v_totals.released_orders,
      'active_orders',v_active_branch_count,'current_standard_queue_count',v_queue->'current_standard_queue_count',
      'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='low_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id)),
      'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='out_of_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id))),
    'order_operations',pg_catalog.jsonb_build_object('current_status_counts',v_status,'peak_ordering_hour',v_peak),
    'customer_activity',pg_catalog.jsonb_build_object('unique_registered_customers',v_unique,
      'walk_in_customer_visits',v_totals.walk_in_orders,'total_customers_served',v_unique+v_totals.walk_in_orders,
      'registered_customers',v_customers),
    'revenue_payments',pg_catalog.jsonb_build_object('collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',CASE WHEN v_totals.successful_payments=0 THEN 0 ELSE pg_catalog.round(v_totals.collected_revenue/v_totals.successful_payments,2) END,
      'by_payment_method',pg_catalog.jsonb_build_object('cash',v_totals.cash_revenue,'gcash_counter',v_totals.gcash_counter_revenue,
        'gcash_online',v_totals.gcash_online_revenue),
      'by_order_type',pg_catalog.jsonb_build_object('registered',v_totals.registered_revenue,'walk_in',v_totals.walk_in_revenue)),
    'daily_sales',v_daily,'service_performance',v_services,'branch_performance',v_branch_rows,
    'resource_utilization',v_movement,'inventory_status',v_inventory,
    'queue_performance',v_queue,'tarpaulin_production',v_tarpaulin);
END $function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres;
REVOKE ALL ON FUNCTION public.get_super_admin_reports(uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_reports(uuid,date,date) TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
