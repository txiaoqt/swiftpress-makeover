GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_branch_admin_dashboard()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.branches
       WHERE id = v_branch_id AND is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress Dashboard requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  WITH branch_orders AS (
    SELECT order_record.*
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
  ), recent_active AS (
    SELECT branch_order.*, queue_record.position AS active_queue_position
    FROM branch_orders AS branch_order
    LEFT JOIN public.queue_entries AS queue_record
      ON queue_record.order_id = branch_order.id
     AND queue_record.branch_id = v_branch_id
     AND queue_record.removed_at IS NULL
    WHERE branch_order.status IN ('pending', 'confirmed', 'processing', 'ready_for_claiming')
    ORDER BY branch_order.created_at DESC, branch_order.id DESC
    LIMIT 10
  )
  SELECT pg_catalog.jsonb_build_object(
    'counts', pg_catalog.jsonb_build_object(
      'active', pg_catalog.count(*) FILTER (WHERE status IN ('pending', 'confirmed', 'processing', 'ready_for_claiming')),
      'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
      'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
      'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
      'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming')
    ),
    'recent_active_orders', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', recent.id,
        'order_reference', recent.order_reference,
        'customer_display_name', recent.customer_display_name_snapshot,
        'order_type', recent.order_type,
        'service_code', recent.service_code,
        'service_display_name', recent.service_display_name_snapshot,
        'total_amount', recent.total_amount,
        'quantity', recent.quantity,
        'total_pages', recent.total_pages,
        'paper_size', recent.paper_size,
        'created_at', recent.created_at,
        'status', recent.status,
        'queue_lane', recent.queue_lane,
        'queue_position', recent.active_queue_position
      ) ORDER BY recent.created_at DESC, recent.id DESC)
      FROM recent_active AS recent
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM branch_orders;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_branch_admin_dashboard()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_dashboard()
  TO authenticated;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres
  GRANTED BY postgres;

NOTIFY pgrst, 'reload schema';
