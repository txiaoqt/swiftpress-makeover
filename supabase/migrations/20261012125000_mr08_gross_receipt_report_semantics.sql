-- Gross receipts remain dated by paid_at. Average order value uses one immutable quote per created order.
BEGIN;
CREATE TEMP TABLE mr08_proc_before ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid IN ('public.get_branch_admin_reports(date,date)'::regprocedure,'public.get_super_admin_reports(uuid,date,date)'::regprocedure);
CREATE TEMP TABLE mr08_memberships_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_super_admin_reporting_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_mr08_average_order_value(p_branch uuid,p_start timestamptz,p_end timestamptz,p_service text DEFAULT NULL)
 RETURNS numeric LANGUAGE sql STABLE SET search_path='pg_catalog' AS $f$
 SELECT COALESCE(round(avg(o.total_amount),2),0) FROM public.orders o
 WHERE (p_branch IS NULL OR o.branch_id=p_branch) AND (p_service IS NULL OR o.service_code=p_service)
 AND o.created_at>=p_start AND o.created_at<p_end
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text) TO swiftpress_super_admin_reporting_owner;
RESET ROLE; SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_admin_reports(date,date)'::regprocedure),chr(13),''))<>'878d5ef0eb028e0bbf314d98c04d2b6d' THEN RAISE EXCEPTION 'Unexpected final reporting baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_admin_reports(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_start_at timestamptz;
  v_end_at timestamptz;
  v_branch record;
  v_orders_received bigint;
  v_confirmed bigint;
  v_completed bigint;
  v_registered_orders bigint;
  v_walk_in_orders bigint;
  v_unique_registered bigint;
  v_released bigint;
  v_revenue numeric(14,2);
  v_payment_count bigint;
  v_active_orders bigint;
  v_current_queue bigint;
  v_low_stock bigint;
  v_peak_hour integer;
  v_status_counts jsonb;
  v_payment_methods jsonb;
  v_revenue_order_type jsonb;
  v_daily jsonb;
  v_services jsonb;
  v_inventory_status jsonb;
  v_inventory_movements jsonb;
  v_queue jsonb;
  v_tarpaulin jsonb;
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

  SELECT pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE confirmed_at >= v_start_at AND confirmed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE completed_at >= v_start_at AND completed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered'),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'walk_in'),
    pg_catalog.count(DISTINCT customer_id) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered' AND customer_id IS NOT NULL),
    pg_catalog.count(*) FILTER (WHERE status <> 'completed' AND closed_at IS NULL)
  INTO v_orders_received, v_confirmed, v_completed, v_registered_orders,
    v_walk_in_orders, v_unique_registered, v_active_orders
  FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.jsonb_build_object(
    'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
    'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
    'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
    'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming'),
    'completed', pg_catalog.count(*) FILTER (WHERE status = 'completed'))
  INTO v_status_counts FROM public.orders WHERE branch_id = v_branch_id AND closed_at IS NULL;

  SELECT pg_catalog.count(*) INTO v_released FROM public.release_records
  WHERE branch_id = v_branch_id AND action_type = 'order_released'
    AND occurred_at >= v_start_at AND occurred_at < v_end_at;

  SELECT COALESCE(pg_catalog.sum(amount), 0::numeric), pg_catalog.count(*)
  INTO v_revenue, v_payment_count FROM public.payments
  WHERE branch_id = v_branch_id AND status = 'successful'
    AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.count(*) INTO v_current_queue FROM public.queue_entries
  WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL;
  SELECT pg_catalog.count(*) INTO v_low_stock FROM public.vw_inventory_status
  WHERE branch_id = v_branch_id AND quantity_on_hand <= minimum_threshold;

  SELECT ordering_hour INTO v_peak_hour FROM (
    SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila', created_at))::integer AS ordering_hour,
      pg_catalog.count(*) AS order_count
    FROM public.orders WHERE branch_id = v_branch_id
      AND created_at >= v_start_at AND created_at < v_end_at
    GROUP BY ordering_hour ORDER BY order_count DESC, ordering_hour ASC LIMIT 1
  ) AS peak;

  SELECT pg_catalog.jsonb_build_object(
    'cash', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'cash'), 0::numeric),
    'gcash_counter', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_counter'), 0::numeric),
    'gcash_online', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_online'), 0::numeric))
  INTO v_payment_methods FROM public.payments WHERE branch_id = v_branch_id
    AND status = 'successful' AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.jsonb_build_object(
    'registered', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'registered'), 0::numeric),
    'walk_in', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'walk_in'), 0::numeric))
  INTO v_revenue_order_type
  FROM public.payments AS payment_record
  JOIN public.orders AS order_record ON order_record.id = payment_record.order_id
    OR (payment_record.order_id IS NULL AND order_record.submission_id = payment_record.submission_id)
  WHERE payment_record.branch_id = v_branch_id AND payment_record.status = 'successful'
    AND payment_record.paid_at >= v_start_at AND payment_record.paid_at < v_end_at;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'date', calendar_day.day::date, 'orders_received', COALESCE(sales.orders_received, 0::bigint),
    'successful_payments', COALESCE(sales.successful_payments, 0::bigint),
    'collected_revenue', COALESCE(sales.collected_revenue, 0::numeric)) ORDER BY calendar_day.day), '[]'::jsonb)
  INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp, p_end_date::timestamp, '1 day'::interval) AS calendar_day(day)
  LEFT JOIN public.vw_daily_sales AS sales ON sales.branch_id = v_branch_id AND sales.activity_date = calendar_day.day::date;

  WITH service_totals AS (
    SELECT service_record.code, service_record.display_name, service_record.sort_order,
      COALESCE(pg_catalog.sum(performance.orders_received), 0::numeric)::bigint AS orders_received,
      COALESCE(pg_catalog.sum(performance.completed_orders), 0::numeric)::bigint AS completed_orders,
      COALESCE(pg_catalog.sum(performance.successful_payments), 0::numeric)::bigint AS successful_payments,
      COALESCE(pg_catalog.sum(performance.collected_revenue), 0::numeric)::numeric(14,2) AS collected_revenue,
      CASE
        WHEN pg_catalog.count(*) FILTER (WHERE performance.orders_received > 0 AND performance.output_quantity IS NULL) > 0 THEN NULL
        ELSE COALESCE(pg_catalog.sum(performance.output_quantity), 0::numeric)::numeric(16,2)
      END AS output_quantity,
      CASE WHEN service_record.code IN ('bw_print', 'colored_print') THEN 'pages'
           WHEN service_record.code = 'book_binding' THEN 'binding jobs' ELSE 'pieces' END AS output_unit
    FROM public.services AS service_record
    LEFT JOIN public.vw_service_performance AS performance
      ON performance.branch_id = v_branch_id AND performance.service_code = service_record.code
     AND performance.activity_date BETWEEN p_start_date AND p_end_date
    WHERE service_record.code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    GROUP BY service_record.code, service_record.display_name, service_record.sort_order
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'service_code', code, 'service_display_name', display_name,
    'orders_received', orders_received,
    'percentage_of_orders', CASE WHEN v_orders_received = 0 THEN 0 ELSE pg_catalog.round(orders_received * 100.0 / v_orders_received, 2) END,
    'completed_orders', completed_orders, 'successful_payments', successful_payments,
    'collected_revenue', collected_revenue,
    'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at,code),
    'output_quantity', output_quantity, 'output_unit', output_unit) ORDER BY sort_order, code)
  INTO v_services FROM service_totals;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'quantity_on_hand', quantity_on_hand, 'minimum_threshold', minimum_threshold,
    'stock_status', stock_status) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_status FROM public.vw_inventory_status WHERE branch_id = v_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment, 'system_adjustment', system_adjustment,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
      pg_catalog.sum(system_adjustment)::numeric(14,4) AS system_adjustment,
      pg_catalog.sum(automatic_consumption)::numeric(14,4) AS automatic_consumption,
      pg_catalog.sum(net_movement)::numeric(14,4) AS net_movement,
      pg_catalog.sum(transaction_count)::bigint AS transaction_count
    FROM public.vw_inventory_movement WHERE branch_id = v_branch_id
      AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit
  ) AS movement;

  SELECT pg_catalog.jsonb_build_object(
    'queue_entries', COALESCE(pg_catalog.sum(queue_entries), 0::numeric),
    'current_queue_count', v_current_queue,
    'average_queue_wait_seconds', CASE WHEN COALESCE(pg_catalog.sum(queue_wait_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(queue_wait_total_seconds) / pg_catalog.sum(queue_wait_sample_count), 2) END,
    'longest_queue_wait_seconds', pg_catalog.max(longest_queue_wait_seconds),
    'average_job_duration_seconds', CASE WHEN COALESCE(pg_catalog.sum(job_duration_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(job_duration_total_seconds) / pg_catalog.sum(job_duration_sample_count), 2) END,
    'average_confirmation_to_ready_seconds', CASE WHEN COALESCE(pg_catalog.sum(turnaround_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(turnaround_total_seconds) / pg_catalog.sum(turnaround_sample_count), 2) END)
  INTO v_queue FROM public.vw_queue_performance WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object(
    'orders_received', COALESCE(pg_catalog.sum(orders_received), 0::numeric),
    'completed_orders', COALESCE(pg_catalog.sum(completed_orders), 0::numeric),
    'pieces_received', COALESCE(pg_catalog.sum(pieces_received), 0::numeric),
    'square_feet_received', COALESCE(pg_catalog.sum(square_feet_received), 0::numeric))
  INTO v_tarpaulin FROM public.vw_tarpaulin_production WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'report', pg_catalog.jsonb_build_object('branch_name', v_branch.name, 'branch_address', v_branch.address,
      'start_date', p_start_date, 'end_date', p_end_date,
      'generated_at', pg_catalog.statement_timestamp(), 'currency', 'PHP'),
    'kpis', pg_catalog.jsonb_build_object('orders_received', v_orders_received, 'confirmed_orders', v_confirmed,
      'completed_orders', v_completed, 'collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_unique_registered + v_walk_in_orders, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_unique_registered + v_walk_in_orders),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$
;
RESET ROLE; SET LOCAL ROLE swiftpress_super_admin_reporting_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_super_admin_reports(uuid,date,date)'::regprocedure),chr(13),''))<>'231503a5f36f4fe900f9795222cd1ea2' THEN RAISE EXCEPTION 'Unexpected final reporting baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_super_admin_reports(p_branch_id uuid, p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
    count(*) FILTER (WHERE status<>'completed' AND closed_at IS NULL)
  INTO v_status,v_active_branch_count FROM public.orders WHERE closed_at IS NULL AND (p_branch_id IS NULL OR branch_id=p_branch_id);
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
    'average_order_value',public.swiftpress_mr08_average_order_value(b.id,v_start,v_end),
    'released_orders',COALESCE(x.released_orders,0),'inventory_transaction_count',COALESCE(x.inventory_transaction_count,0),
    'active_orders',(SELECT count(*) FROM public.orders o WHERE o.branch_id=b.id AND o.status<>'completed' AND o.closed_at IS NULL),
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
    'collected_revenue',z.collected_revenue,'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end,z.service_code),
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
    'manual_restock',m.manual_restock,'manual_adjustment',m.manual_adjustment,'system_adjustment',m.system_adjustment,'automatic_consumption',m.automatic_consumption,
    'consumption_in_reporting_unit',CASE WHEN m.reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(m.automatic_consumption/m.units_per_reporting_unit,4) END,
    'net_movement',m.net_movement,'transaction_count',m.transaction_count)
    ORDER BY pg_catalog.lower(b.name),m.item_display_name,m.item_code),'[]'::jsonb) INTO v_movement
  FROM (SELECT branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit,
    sum(manual_restock)::numeric(14,4) manual_restock,sum(manual_adjustment)::numeric(14,4) manual_adjustment,sum(system_adjustment)::numeric(14,4) system_adjustment,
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
      'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end),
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
      'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end),
      'by_payment_method',pg_catalog.jsonb_build_object('cash',v_totals.cash_revenue,'gcash_counter',v_totals.gcash_counter_revenue,
        'gcash_online',v_totals.gcash_online_revenue),
      'by_order_type',pg_catalog.jsonb_build_object('registered',v_totals.registered_revenue,'walk_in',v_totals.walk_in_revenue)),
    'daily_sales',v_daily,'service_performance',v_services,'branch_performance',v_branch_rows,
    'resource_utilization',v_movement,'inventory_status',v_inventory,
    'queue_performance',v_queue,'tarpaulin_production',v_tarpaulin);
END $function$
;
RESET ROLE; REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF EXISTS(SELECT 1 FROM mr08_proc_before b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM mr08_memberships_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_memberships_before)) THEN RAISE EXCEPTION 'MR-08 report metadata or authority changed' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
