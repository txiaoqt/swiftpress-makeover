BEGIN;

-- BA-1 exposes only assigned-branch, read-only projections.  The existing
-- protected Registered-Customer order owner already has the narrowly scoped
-- table privileges and RLS policies required by the service operation RPCs.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_branch_admin_context()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR public.current_branch_id() IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Branch Admin access requires an active assigned profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'display_name', profile_record.full_name,
    'branch', pg_catalog.jsonb_build_object(
      'name', branch_record.name,
      'address', branch_record.address
    )
  )
  INTO v_result
  FROM public.profiles AS profile_record
  JOIN public.branches AS branch_record
    ON branch_record.id = profile_record.branch_id
   AND branch_record.is_active = true
  WHERE profile_record.id = public.current_profile_id()
    AND profile_record.role = 'branch_admin'
    AND profile_record.is_active = true
    AND profile_record.branch_id = public.current_branch_id();

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Branch Admin branch assignment is unavailable'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_result;
END;
$function$;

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
    SELECT *
    FROM branch_orders
    WHERE status IN ('pending', 'confirmed', 'processing', 'ready_for_claiming')
    ORDER BY created_at DESC, id DESC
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
        'status', recent.status
      ) ORDER BY recent.created_at DESC, recent.id DESC)
      FROM recent_active AS recent
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM branch_orders;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_branch_admin_orders(
  p_status text DEFAULT 'pending',
  p_service text DEFAULT NULL,
  p_order_type text DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_page integer DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_page integer;
  v_search text;
  v_total bigint;
  v_items jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.branches WHERE id = v_branch_id AND is_active = true) THEN
    RAISE EXCEPTION 'SwiftPress Orders requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_status IS NULL OR p_status NOT IN ('pending', 'confirmed', 'processing', 'ready_for_claiming', 'completed') THEN
    RAISE EXCEPTION 'SwiftPress Orders status filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_service IS NOT NULL AND p_service NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing') THEN
    RAISE EXCEPTION 'SwiftPress Orders service filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_order_type IS NOT NULL AND p_order_type NOT IN ('registered', 'walk_in') THEN
    RAISE EXCEPTION 'SwiftPress Orders type filter is invalid' USING ERRCODE = '22023';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;
  v_search := NULLIF(pg_catalog.btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL AND pg_catalog.length(v_search) > 100 THEN
    RAISE EXCEPTION 'SwiftPress Orders search is too long' USING ERRCODE = '22023';
  END IF;

  WITH filtered AS (
    SELECT order_record.*
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.status::text = p_status
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
  )
  SELECT pg_catalog.count(*) INTO v_total FROM filtered;

  WITH filtered AS (
    SELECT order_record.*
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.status::text = p_status
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
    ORDER BY order_record.created_at DESC, order_record.id DESC
    LIMIT 25 OFFSET ((v_page - 1) * 25)
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', filtered.id,
    'order_reference', filtered.order_reference,
    'customer_display_name', filtered.customer_display_name_snapshot,
    'order_type', filtered.order_type,
    'service_code', filtered.service_code,
    'service_display_name', filtered.service_display_name_snapshot,
    'total_amount', filtered.total_amount,
    'quantity', filtered.quantity,
    'total_pages', filtered.total_pages,
    'paper_size', filtered.paper_size,
    'created_at', filtered.created_at,
    'status', filtered.status
  ) ORDER BY filtered.created_at DESC, filtered.id DESC), '[]'::jsonb)
  INTO v_items FROM filtered;

  RETURN pg_catalog.jsonb_build_object(
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0 ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_branch_admin_order_detail(p_order_id uuid)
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
     OR NOT EXISTS (SELECT 1 FROM public.branches WHERE id = v_branch_id AND is_active = true) THEN
    RAISE EXCEPTION 'SwiftPress Order Details requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'id', order_record.id,
    'order_reference', order_record.order_reference,
    'customer_display_name', order_record.customer_display_name_snapshot,
    'order_type', order_record.order_type,
    'status', order_record.status,
    'service_code', order_record.service_code,
    'service_display_name', order_record.service_display_name_snapshot,
    'branch_name', branch_record.name,
    'quantity', order_record.quantity,
    'paper_size', order_record.paper_size,
    'paper_stock_display_name', order_record.pricing_snapshot->>'paper_stock_display_name',
    'total_pages', order_record.total_pages,
    'printable_pages', CASE WHEN order_record.service_code IN ('bw_print', 'colored_print') THEN (order_record.pricing_snapshot->>'printable_pages_per_copy')::integer END,
    'blank_pages', CASE WHEN order_record.service_code IN ('bw_print', 'colored_print') THEN (order_record.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer END,
    'total_amount', order_record.total_amount,
    'created_at', order_record.created_at,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'ready_at', order_record.ready_at,
    'completed_at', order_record.completed_at,
    'estimate', CASE WHEN estimate_record.order_id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
      'mode', estimate_record.calculation_mode,
      'status', estimate_record.status,
      'queue_wait_seconds', estimate_record.queue_wait_seconds,
      'job_duration_seconds', estimate_record.job_duration_seconds,
      'earliest_ready_at', estimate_record.earliest_ready_at,
      'latest_ready_at', estimate_record.latest_ready_at,
      'unavailable_reason', estimate_record.unavailable_reason
    ) END,
    'payment', (
      SELECT pg_catalog.jsonb_build_object(
        'method', payment_record.method,
        'status', payment_record.status,
        'amount', payment_record.amount,
        'paid_at', payment_record.paid_at
      )
      FROM public.payments AS payment_record
      WHERE payment_record.order_id = order_record.id
         OR (payment_record.order_id IS NULL AND payment_record.submission_id = order_record.submission_id)
      ORDER BY (payment_record.status = 'successful') DESC, payment_record.created_at DESC
      LIMIT 1
    ),
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', file_record.id,
        'original_file_name', file_record.original_file_name,
        'mime_type', file_record.mime_type,
        'extension', file_record.extension,
        'page_count', file_record.page_count,
        'created_at', file_record.created_at
      ) ORDER BY file_record.file_sequence)
      FROM public.order_files AS file_record
      WHERE file_record.order_id = order_record.id AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'history', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'from_status', history_record.from_status,
        'to_status', history_record.to_status,
        'changed_at', history_record.changed_at,
        'reason', history_record.reason
      ) ORDER BY history_record.changed_at, history_record.id)
      FROM public.order_status_history AS history_record
      WHERE history_record.order_id = order_record.id
    ), '[]'::jsonb),
    'cost_items', COALESCE(order_record.pricing_snapshot->'cost_items', '[]'::jsonb),
    'page_analyses', COALESCE(order_record.pricing_snapshot->'page_analyses', '[]'::jsonb),
    'finishing_items', COALESCE(order_record.pricing_snapshot->'finishing_items', '[]'::jsonb),
    'photo_configuration', CASE WHEN order_record.service_code = 'photo_print' THEN order_record.pricing_snapshot->'photo_configuration' END,
    'tarpaulin_configuration', CASE WHEN order_record.service_code = 'tarpaulin_printing' THEN order_record.pricing_snapshot->'tarpaulin_configuration' END
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record ON branch_record.id = order_record.branch_id
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  WHERE order_record.id = p_order_id AND order_record.branch_id = v_branch_id;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_branch_admin_context() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_branch_admin_dashboard() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_branch_admin_order_detail(uuid) FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.get_branch_admin_context() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_dashboard() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_order_detail(uuid) TO authenticated;

RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

NOTIFY pgrst, 'reload schema';

COMMIT;
