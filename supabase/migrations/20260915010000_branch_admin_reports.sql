BEGIN;

-- BA-7 adds a read-only reporting layer over the authoritative operational
-- records.  The internal views have no browser ACL; the assigned-branch RPC is
-- the sole application boundary.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

CREATE VIEW public.vw_daily_sales AS
WITH order_activity AS (
  SELECT
    order_record.branch_id,
    (pg_catalog.timezone('Asia/Manila', order_record.created_at))::date AS activity_date,
    pg_catalog.count(*)::bigint AS orders_received
  FROM public.orders AS order_record
  GROUP BY order_record.branch_id, activity_date
), payment_activity AS (
  SELECT
    payment_record.branch_id,
    (pg_catalog.timezone('Asia/Manila', payment_record.paid_at))::date AS activity_date,
    pg_catalog.count(*)::bigint AS successful_payments,
    COALESCE(pg_catalog.sum(payment_record.amount), 0::numeric)::numeric(14,2) AS collected_revenue
  FROM public.payments AS payment_record
  WHERE payment_record.status = 'successful'::public.payment_status
    AND payment_record.paid_at IS NOT NULL
  GROUP BY payment_record.branch_id, activity_date
)
SELECT
  COALESCE(order_activity.branch_id, payment_activity.branch_id) AS branch_id,
  COALESCE(order_activity.activity_date, payment_activity.activity_date) AS activity_date,
  COALESCE(order_activity.orders_received, 0::bigint)::bigint AS orders_received,
  COALESCE(payment_activity.successful_payments, 0::bigint)::bigint AS successful_payments,
  COALESCE(payment_activity.collected_revenue, 0::numeric)::numeric(14,2) AS collected_revenue
FROM order_activity
FULL JOIN payment_activity
  ON payment_activity.branch_id = order_activity.branch_id
 AND payment_activity.activity_date = order_activity.activity_date;

CREATE VIEW public.vw_service_performance AS
WITH events AS (
  SELECT order_record.branch_id, order_record.service_code,
    (pg_catalog.timezone('Asia/Manila', order_record.created_at))::date AS activity_date,
    1::bigint AS orders_received, 0::bigint AS completed_orders,
    0::bigint AS successful_payments, 0::numeric AS collected_revenue,
    CASE
      WHEN order_record.service_code IN ('bw_print', 'colored_print')
        THEN COALESCE(order_record.total_pages, 0) * order_record.quantity
      WHEN order_record.service_code = 'photo_print' THEN
        CASE
          WHEN pg_catalog.jsonb_typeof(order_record.pricing_snapshot->'photo_configuration'->'total_physical_pieces') = 'number'
            AND (order_record.pricing_snapshot->'photo_configuration'->>'total_physical_pieces')::numeric >= 0
          THEN (order_record.pricing_snapshot->'photo_configuration'->>'total_physical_pieces')::numeric
          ELSE NULL
        END
      ELSE order_record.quantity
    END::numeric AS output_quantity
  FROM public.orders AS order_record
  UNION ALL
  SELECT order_record.branch_id, order_record.service_code,
    (pg_catalog.timezone('Asia/Manila', order_record.completed_at))::date,
    0, 1, 0, 0, 0
  FROM public.orders AS order_record
  WHERE order_record.completed_at IS NOT NULL
  UNION ALL
  SELECT payment_record.branch_id, order_record.service_code,
    (pg_catalog.timezone('Asia/Manila', payment_record.paid_at))::date,
    0, 0, 1, payment_record.amount, 0
  FROM public.payments AS payment_record
  JOIN public.orders AS order_record
    ON order_record.id = payment_record.order_id
    OR (payment_record.order_id IS NULL AND order_record.submission_id = payment_record.submission_id)
  WHERE payment_record.status = 'successful'::public.payment_status
    AND payment_record.paid_at IS NOT NULL
)
SELECT events.branch_id, events.service_code, service_record.display_name AS service_display_name,
  events.activity_date,
  pg_catalog.sum(events.orders_received)::bigint AS orders_received,
  pg_catalog.sum(events.completed_orders)::bigint AS completed_orders,
  pg_catalog.sum(events.successful_payments)::bigint AS successful_payments,
  pg_catalog.sum(events.collected_revenue)::numeric(14,2) AS collected_revenue,
  CASE
    WHEN pg_catalog.count(*) FILTER (WHERE events.orders_received > 0 AND events.output_quantity IS NULL) > 0 THEN NULL
    ELSE pg_catalog.sum(events.output_quantity)::numeric(16,2)
  END AS output_quantity,
  CASE WHEN events.service_code IN ('bw_print', 'colored_print') THEN 'pages'
       WHEN events.service_code = 'book_binding' THEN 'binding jobs'
       ELSE 'pieces' END::text AS output_unit
FROM events
JOIN public.services AS service_record ON service_record.code = events.service_code
GROUP BY events.branch_id, events.service_code, service_record.display_name, events.activity_date;

CREATE VIEW public.vw_inventory_status AS
SELECT balance.branch_id, item.id AS inventory_item_id, item.code AS item_code,
  item.display_name AS item_display_name, item.category, item.base_unit::text AS base_unit,
  item.reporting_unit::text AS reporting_unit,
  item.units_per_reporting_unit, balance.quantity_on_hand, balance.minimum_threshold,
  CASE WHEN balance.quantity_on_hand = 0 THEN 'out_of_stock'
       WHEN balance.quantity_on_hand <= balance.minimum_threshold THEN 'low_stock'
       ELSE 'in_stock' END::text AS stock_status
FROM public.branch_inventory AS balance
JOIN public.inventory_items AS item ON item.id = balance.inventory_item_id
WHERE item.is_active = true;

CREATE VIEW public.vw_inventory_movement AS
SELECT transaction_record.branch_id, transaction_record.inventory_item_id,
  item.code AS item_code, item.display_name AS item_display_name,
  item.category, item.base_unit::text AS base_unit,
  item.reporting_unit::text AS reporting_unit, item.units_per_reporting_unit,
  (pg_catalog.timezone('Asia/Manila', transaction_record.created_at))::date AS activity_date,
  COALESCE(pg_catalog.sum(transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'manual_restock'), 0::numeric)::numeric(14,4) AS manual_restock,
  COALESCE(pg_catalog.sum(transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'manual_adjustment'), 0::numeric)::numeric(14,4) AS manual_adjustment,
  COALESCE(pg_catalog.sum(-transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'automatic_deduction'), 0::numeric)::numeric(14,4) AS automatic_consumption,
  pg_catalog.sum(transaction_record.quantity_delta)::numeric(14,4) AS net_movement,
  pg_catalog.count(*)::bigint AS transaction_count
FROM public.inventory_transactions AS transaction_record
JOIN public.inventory_items AS item ON item.id = transaction_record.inventory_item_id
GROUP BY transaction_record.branch_id, transaction_record.inventory_item_id,
  item.code, item.display_name, item.category, item.base_unit, item.reporting_unit,
  item.units_per_reporting_unit, activity_date;

CREATE VIEW public.vw_tarpaulin_production AS
WITH events AS (
  SELECT order_record.branch_id,
    (pg_catalog.timezone('Asia/Manila', order_record.created_at))::date AS activity_date,
    1::bigint AS orders_received, 0::bigint AS completed_orders,
    order_record.quantity::bigint AS pieces_received,
    (detail.area_sq_ft * order_record.quantity)::numeric AS square_feet_received
  FROM public.orders AS order_record
  JOIN public.submission_tarpaulin_details AS detail
    ON detail.submission_id = order_record.submission_id
  WHERE order_record.service_code = 'tarpaulin_printing'
  UNION ALL
  SELECT order_record.branch_id,
    (pg_catalog.timezone('Asia/Manila', order_record.completed_at))::date,
    0, 1, 0, 0
  FROM public.orders AS order_record
  WHERE order_record.service_code = 'tarpaulin_printing'
    AND order_record.completed_at IS NOT NULL
)
SELECT branch_id, activity_date,
  pg_catalog.sum(orders_received)::bigint AS orders_received,
  pg_catalog.sum(completed_orders)::bigint AS completed_orders,
  pg_catalog.sum(pieces_received)::bigint AS pieces_received,
  pg_catalog.sum(square_feet_received)::numeric(16,2) AS square_feet_received
FROM events
GROUP BY branch_id, activity_date;

CREATE VIEW public.vw_queue_performance AS
SELECT queue_record.branch_id,
  (pg_catalog.timezone('Asia/Manila', queue_record.enqueued_at))::date AS activity_date,
  pg_catalog.count(*)::bigint AS queue_entries,
  pg_catalog.count(*) FILTER (WHERE order_record.processing_started_at >= queue_record.enqueued_at) AS queue_wait_sample_count,
  COALESCE(pg_catalog.sum(EXTRACT(epoch FROM (order_record.processing_started_at - queue_record.enqueued_at)))
    FILTER (WHERE order_record.processing_started_at >= queue_record.enqueued_at), 0::numeric)::numeric(16,2) AS queue_wait_total_seconds,
  (pg_catalog.max(EXTRACT(epoch FROM (order_record.processing_started_at - queue_record.enqueued_at)))
    FILTER (WHERE order_record.processing_started_at >= queue_record.enqueued_at))::numeric(14,2) AS longest_queue_wait_seconds,
  pg_catalog.count(*) FILTER (WHERE order_record.ready_at >= order_record.processing_started_at) AS job_duration_sample_count,
  COALESCE(pg_catalog.sum(EXTRACT(epoch FROM (order_record.ready_at - order_record.processing_started_at)))
    FILTER (WHERE order_record.ready_at >= order_record.processing_started_at), 0::numeric)::numeric(16,2) AS job_duration_total_seconds,
  pg_catalog.count(*) FILTER (WHERE order_record.ready_at >= order_record.confirmed_at) AS turnaround_sample_count,
  COALESCE(pg_catalog.sum(EXTRACT(epoch FROM (order_record.ready_at - order_record.confirmed_at)))
    FILTER (WHERE order_record.ready_at >= order_record.confirmed_at), 0::numeric)::numeric(16,2) AS turnaround_total_seconds
FROM public.queue_entries AS queue_record
JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
WHERE queue_record.queue_lane = 'standard'::public.queue_lane
  AND order_record.queue_lane = 'standard'::public.queue_lane
GROUP BY queue_record.branch_id, activity_date;

CREATE FUNCTION public.get_branch_admin_reports(p_start_date date, p_end_date date)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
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
    pg_catalog.count(*) FILTER (WHERE status <> 'completed')
  INTO v_orders_received, v_confirmed, v_completed, v_registered_orders,
    v_walk_in_orders, v_unique_registered, v_active_orders
  FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.jsonb_build_object(
    'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
    'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
    'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
    'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming'),
    'completed', pg_catalog.count(*) FILTER (WHERE status = 'completed'))
  INTO v_status_counts FROM public.orders WHERE branch_id = v_branch_id;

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
    'date', calendar_day.day, 'orders_received', COALESCE(sales.orders_received, 0::bigint),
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
    'average_order_value', CASE WHEN successful_payments = 0 THEN 0 ELSE pg_catalog.round(collected_revenue / successful_payments, 2) END,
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
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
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
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_unique_registered + v_walk_in_orders, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_unique_registered + v_walk_in_orders),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$;

REVOKE ALL ON public.vw_daily_sales, public.vw_service_performance,
  public.vw_inventory_status, public.vw_inventory_movement,
  public.vw_tarpaulin_production, public.vw_queue_performance
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.get_branch_admin_reports(date, date)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_reports(date, date) TO authenticated;

COMMENT ON FUNCTION public.get_branch_admin_reports(date, date) IS
  'Returns one read-only, assigned-branch operational report for an active Branch Admin and an inclusive Manila calendar-date range.';

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst, 'reload schema';

COMMIT;
