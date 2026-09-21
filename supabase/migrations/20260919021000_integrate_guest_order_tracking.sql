BEGIN;

GRANT swiftpress_registered_order_owner, swiftpress_function_owner
TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public
TO swiftpress_registered_order_owner, swiftpress_function_owner;

-- DB-1B already supplies the protected Guest SELECT surfaces for orders and
-- order_status_history. Estimates need one read-only lifecycle surface for
-- the trusted Guest tracking request.
CREATE POLICY order_estimates_guest_tracking_owner_select
ON public.order_estimates
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND queue_lane = 'standard'
  AND EXISTS (
    SELECT 1
    FROM public.orders AS order_record
    WHERE order_record.id = order_estimates.order_id
      AND order_record.branch_id = order_estimates.branch_id
      AND order_record.order_type = 'walk_in'
      AND order_record.customer_id IS NULL
      AND order_record.guest_session_id IS NOT NULL
      AND order_record.service_code IN (
        'book_binding', 'bw_print', 'colored_print', 'photo_print'
      )
      AND order_record.queue_lane = 'standard'
      AND order_record.status IN ('confirmed', 'processing')
  )
);

SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_guest_order_tracking_engine(
  p_order_id uuid,
  p_guest_session_id uuid,
  p_guest_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF p_order_id IS NULL
     OR p_guest_session_id IS NULL
     OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest tracking input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest tracking requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'service_code', order_record.service_code,
    'service_display_name', order_record.service_display_name_snapshot,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'status', order_record.status,
    'quantity', order_record.quantity,
    'paper_size', order_record.paper_size,
    'total_pages', order_record.total_pages,
    'total_amount', order_record.total_amount,
    'created_at', order_record.created_at,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'ready_at', order_record.ready_at,
    'completed_at', order_record.completed_at,
    'estimate', CASE
      WHEN estimate_record.order_id IS NULL THEN NULL
      ELSE pg_catalog.jsonb_build_object(
        'status', estimate_record.status,
        'earliest_ready_at', estimate_record.earliest_ready_at,
        'latest_ready_at', estimate_record.latest_ready_at,
        'unavailable_reason', estimate_record.unavailable_reason,
        'calculated_at', estimate_record.calculated_at
      )
    END,
    'history', COALESCE(history_record.items, '[]'::jsonb)
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record
    ON branch_record.id = order_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = order_record.service_code
   AND service_record.is_active
   AND service_record.allows_walk_in_orders
  LEFT JOIN public.order_estimates AS estimate_record
    ON estimate_record.order_id = order_record.id
   AND estimate_record.branch_id = order_record.branch_id
   AND estimate_record.queue_lane = 'standard'
  LEFT JOIN LATERAL (
    SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'from_status', history_item.from_status,
        'to_status', history_item.to_status,
        'reason', CASE history_item.to_status
          WHEN 'pending' THEN 'Order created'
          WHEN 'confirmed' THEN 'Payment confirmed'
          WHEN 'processing' THEN 'Production started'
          WHEN 'ready_for_claiming' THEN 'Order ready for claiming'
          ELSE NULL
        END,
        'changed_at', history_item.changed_at
      )
      ORDER BY history_item.changed_at, history_item.id
    ) AS items
    FROM public.order_status_history AS history_item
    WHERE history_item.order_id = order_record.id
  ) AS history_record ON true
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = p_guest_branch_id
    AND order_record.guest_session_id = p_guest_session_id
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.service_code IN (
      'book_binding', 'bw_print', 'colored_print', 'photo_print'
    )
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN (
      'pending', 'confirmed', 'processing', 'ready_for_claiming'
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest order tracking is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_guest_order_tracking_engine(uuid,uuid,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_order_tracking_engine(uuid,uuid,uuid)
TO swiftpress_registered_order_owner, swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request()
TO swiftpress_function_owner;

RESET ROLE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.get_guest_order_tracking(
  p_session_id uuid,
  p_access_token text,
  p_order_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_session jsonb;
  v_branch_id uuid;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest tracking requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  v_session := public.validate_guest_access_token(p_session_id, p_access_token);
  v_branch_id := (v_session ->> 'branch_id')::uuid;

  RETURN public.get_guest_order_tracking_engine(
    p_order_id,
    p_session_id,
    v_branch_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_guest_order_tracking(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_order_tracking(uuid,text,uuid)
TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public
FROM swiftpress_registered_order_owner, swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner, swiftpress_function_owner FROM postgres;

NOTIFY pgrst, 'reload schema';

COMMIT;
