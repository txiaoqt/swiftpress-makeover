-- SwiftPress: bounded, read-only Branch Admin reporting execution.
-- This migration never alters business records, report schemas, financial
-- classification, access policies, role grants, or verified-receipt rules.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
DO $baseline$
BEGIN
 IF current_user <> 'postgres'
    OR NOT EXISTS (
      SELECT 1 FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure
        AND proowner='swiftpress_registered_order_owner'::regrole
        AND prosecdef AND provolatile='s'
        AND proconfig=ARRAY['search_path=pg_catalog']::text[]
        AND md5(replace(prosrc,E'\r\n',E'\n'))='14ad9aec19f72f6da72087b9e8cbb499'
    )
    OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
    OR NOT EXISTS (
      SELECT 1 FROM pg_auth_members m
      WHERE m.member='postgres'::regrole
        AND m.roleid='swiftpress_registered_order_owner'::regrole
        AND m.grantor='supabase_admin'::regrole
        AND m.admin_option AND NOT m.inherit_option AND NOT m.set_option
    )
    OR EXISTS (
      SELECT 1 FROM pg_auth_members m
      WHERE m.member='postgres'::regrole
        AND m.roleid='swiftpress_registered_order_owner'::regrole
        AND m.grantor='postgres'::regrole
    ) THEN
    RAISE EXCEPTION 'Reporting baseline changed: Architecture reconciliation required' USING ERRCODE='55000';
 END IF;
END $baseline$;

-- Existing protected-owner update protocol: acquire only transaction-scoped
-- SET membership and CREATE privilege, then revoke both before commit.
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;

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
  v_customers_served bigint;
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

  -- AR-01: served is distinct noncancelled registered intake plus noncancelled Walk-in visits.
  -- Historical intake/customer-activity projections remain unchanged.
  SELECT pg_catalog.count(DISTINCT customer_id) FILTER (WHERE order_type='registered')
    + pg_catalog.count(*) FILTER (WHERE order_type='walk_in')
  INTO v_customers_served
  FROM public.orders WHERE branch_id=v_branch_id AND closed_at IS NULL
    AND created_at>=v_start_at AND created_at<v_end_at;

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

  -- Consolidate the three operating-receipt scans into one bounded,
  -- MATERIALIZED snapshot. Keep unmatched receipt rows in overall counts,
  -- but exclude them from the order-type partition (as the original JOIN did).
  WITH scoped_receipts AS MATERIALIZED (
    SELECT payment_id, order_id, amount, method FROM public.vw_mr08_verified_receipts
    WHERE branch_id = v_branch_id AND category = 'operating'
      AND paid_at >= v_start_at AND paid_at < v_end_at
  )
  SELECT COALESCE(pg_catalog.sum(receipt.amount),0::numeric),
    pg_catalog.count(receipt.payment_id),
    pg_catalog.jsonb_build_object(
      'cash', COALESCE(pg_catalog.sum(receipt.amount) FILTER (WHERE receipt.method='cash'),0::numeric),
      'gcash_counter', COALESCE(pg_catalog.sum(receipt.amount) FILTER (WHERE receipt.method='gcash_counter'),0::numeric),
      'gcash_online', COALESCE(pg_catalog.sum(receipt.amount) FILTER (WHERE receipt.method='gcash_online'),0::numeric)),
    pg_catalog.jsonb_build_object(
      'registered', COALESCE(pg_catalog.sum(receipt.amount) FILTER (WHERE orders.order_type='registered'),0::numeric),
      'walk_in', COALESCE(pg_catalog.sum(receipt.amount) FILTER (WHERE orders.order_type='walk_in'),0::numeric))
  INTO v_revenue,v_payment_count,v_payment_methods,v_revenue_order_type
  FROM scoped_receipts receipt
  LEFT JOIN public.orders orders ON orders.id=receipt.order_id;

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

  -- Restrict daily source rows to the selected branch and Manila-local date
  -- boundaries *before* grouping. Never build all-branch daily sales first.
  WITH order_days AS (
    SELECT pg_catalog.timezone('Asia/Manila',created_at)::date AS activity_date,
      pg_catalog.count(*) AS orders_received
    FROM public.orders WHERE branch_id=v_branch_id
      AND created_at>=v_start_at AND created_at<v_end_at
    GROUP BY 1
  ), receipt_days AS (
    SELECT pg_catalog.timezone('Asia/Manila',paid_at)::date AS activity_date,
      pg_catalog.count(*) AS successful_payments,
      COALESCE(pg_catalog.sum(amount),0::numeric)::numeric(14,2) AS collected_revenue
    FROM public.vw_mr08_verified_receipts
    WHERE branch_id=v_branch_id AND category='operating' AND paid_at IS NOT NULL
      AND paid_at>=v_start_at AND paid_at<v_end_at
    GROUP BY 1
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'date', calendar_day.day::date, 'orders_received', COALESCE(ord.orders_received,0::bigint),
    'successful_payments', COALESCE(pay.successful_payments,0::bigint),
    'collected_revenue', COALESCE(pay.collected_revenue,0::numeric))
    ORDER BY calendar_day.day),'[]'::jsonb)
  INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp,p_end_date::timestamp,'1 day'::interval) AS calendar_day(day)
  LEFT JOIN order_days ord ON ord.activity_date=calendar_day.day::date
  LEFT JOIN receipt_days pay ON pay.activity_date=calendar_day.day::date;

  -- Preserve the service-performance view's three event cohorts, now
  -- filtering each cohort at its authoritative event timestamp before UNION.
  WITH service_events AS (
    SELECT o.service_code,
      1::bigint AS orders_received,0::bigint AS completed_orders,
      0::bigint AS successful_payments,0::numeric AS collected_revenue,
      CASE WHEN o.service_code IN ('bw_print','colored_print') THEN
        (COALESCE(o.total_pages,0)*o.quantity)::numeric
      WHEN o.service_code='photo_print' THEN
        CASE WHEN pg_catalog.jsonb_typeof(o.pricing_snapshot->'photo_configuration'->'total_physical_pieces')='number'
          AND (o.pricing_snapshot->'photo_configuration'->>'total_physical_pieces')::numeric>=0
          THEN (o.pricing_snapshot->'photo_configuration'->>'total_physical_pieces')::numeric
          ELSE NULL::numeric END
      ELSE o.quantity::numeric END AS output_quantity
    FROM public.orders o WHERE o.branch_id=v_branch_id
      AND o.created_at>=v_start_at AND o.created_at<v_end_at
    UNION ALL
    SELECT o.service_code,0::bigint,1::bigint,0::bigint,0::numeric,0::numeric
    FROM public.orders o WHERE o.branch_id=v_branch_id
      AND o.completed_at>=v_start_at AND o.completed_at<v_end_at
    UNION ALL
    SELECT o.service_code,0::bigint,0::bigint,1::bigint,r.amount,0::numeric
    FROM public.vw_mr08_verified_receipts r
    JOIN public.orders o ON o.id=r.order_id
    WHERE r.branch_id=v_branch_id AND r.category='operating' AND r.paid_at IS NOT NULL
      AND r.paid_at>=v_start_at AND r.paid_at<v_end_at
  ), service_totals AS (
    SELECT s.code,s.display_name,s.sort_order,
      COALESCE(pg_catalog.sum(ev.orders_received),0::numeric)::bigint AS orders_received,
      COALESCE(pg_catalog.sum(ev.completed_orders),0::numeric)::bigint AS completed_orders,
      COALESCE(pg_catalog.sum(ev.successful_payments),0::numeric)::bigint AS successful_payments,
      COALESCE(pg_catalog.sum(ev.collected_revenue),0::numeric)::numeric(14,2) AS collected_revenue,
      CASE WHEN pg_catalog.count(*) FILTER (WHERE ev.orders_received>0 AND ev.output_quantity IS NULL)>0
        THEN NULL::numeric
        ELSE COALESCE(pg_catalog.sum(ev.output_quantity),0::numeric)::numeric(16,2) END AS output_quantity,
      CASE WHEN s.code IN ('bw_print','colored_print') THEN 'pages'
        WHEN s.code='book_binding' THEN 'binding jobs' ELSE 'pieces' END AS output_unit
    FROM public.services s LEFT JOIN service_events ev ON ev.service_code=s.code
    WHERE s.code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    GROUP BY s.code,s.display_name,s.sort_order
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'service_code',code,'service_display_name',display_name,
    'orders_received',orders_received,
    'percentage_of_orders',CASE WHEN v_orders_received=0 THEN 0
      ELSE pg_catalog.round(orders_received*100.0/v_orders_received,2) END,
    'completed_orders',completed_orders,'successful_payments',successful_payments,
    'collected_revenue',collected_revenue,
    'average_order_value',public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at,code),
    'output_quantity',output_quantity,'output_unit',output_unit)
    ORDER BY sort_order,code)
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
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment, 'system_adjustment', system_adjustment, 'transfer_dispatch', transfer_dispatch, 'transfer_receipt', transfer_receipt, 'transfer_return', transfer_return,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
      pg_catalog.sum(system_adjustment)::numeric(14,4) AS system_adjustment,
      pg_catalog.sum(transfer_dispatch)::numeric(14,4) AS transfer_dispatch,
      pg_catalog.sum(transfer_receipt)::numeric(14,4) AS transfer_receipt,
      pg_catalog.sum(transfer_return)::numeric(14,4) AS transfer_return,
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
    'reporting_contract_version',2,
    'financial_reconciliation',public.swiftpress_mr08_receipt_reconciliation(v_branch_id,p_start_date,p_end_date),
    'report', pg_catalog.jsonb_build_object('branch_name', v_branch.name, 'branch_address', v_branch.address,
      'start_date', p_start_date, 'end_date', p_end_date,
      'generated_at', pg_catalog.statement_timestamp(), 'currency', 'PHP'),
    'kpis', pg_catalog.jsonb_build_object('orders_received', v_orders_received, 'confirmed_orders', v_confirmed,
      'completed_orders', v_completed, 'collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_customers_served, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_customers_served),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
COMMIT;
