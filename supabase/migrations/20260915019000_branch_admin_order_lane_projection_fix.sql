GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;

SET ROLE swiftpress_registered_order_owner;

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
     OR NOT EXISTS (
       SELECT 1 FROM public.branches
       WHERE id = v_branch_id AND is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress Orders requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_status IS NULL OR p_status NOT IN (
    'pending','confirmed','processing','ready_for_claiming','completed'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders status filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_service IS NOT NULL AND p_service NOT IN (
    'bw_print','colored_print','book_binding','photo_print','tarpaulin_printing'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders service filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_order_type IS NOT NULL AND p_order_type NOT IN ('registered','walk_in') THEN
    RAISE EXCEPTION 'SwiftPress Orders type filter is invalid' USING ERRCODE = '22023';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;
  v_search := NULLIF(pg_catalog.btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL AND pg_catalog.length(v_search) > 100 THEN
    RAISE EXCEPTION 'SwiftPress Orders search is too long' USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_total
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.status::text = p_status
    AND (p_service IS NULL OR order_record.service_code = p_service)
    AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
    AND (v_search IS NULL
      OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
      OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0);

  WITH filtered AS (
    SELECT order_record.*, queue_record.position AS active_queue_position
    FROM public.orders AS order_record
    LEFT JOIN public.queue_entries AS queue_record
      ON queue_record.order_id = order_record.id
     AND queue_record.branch_id = v_branch_id
     AND queue_record.removed_at IS NULL
    WHERE order_record.branch_id = v_branch_id
      AND order_record.status::text = p_status
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
    ORDER BY
      CASE WHEN p_status <> 'completed' THEN order_record.created_at END ASC,
      CASE WHEN p_status <> 'completed' THEN order_record.id END ASC,
      CASE WHEN p_status = 'completed' THEN order_record.completed_at END DESC NULLS LAST,
      CASE WHEN p_status = 'completed' THEN order_record.created_at END DESC,
      CASE WHEN p_status = 'completed' THEN order_record.id END DESC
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
    'status', filtered.status,
    'queue_lane', filtered.queue_lane,
    'queue_position', filtered.active_queue_position
  ) ORDER BY
    CASE WHEN p_status <> 'completed' THEN filtered.created_at END ASC,
    CASE WHEN p_status <> 'completed' THEN filtered.id END ASC,
    CASE WHEN p_status = 'completed' THEN filtered.completed_at END DESC NULLS LAST,
    CASE WHEN p_status = 'completed' THEN filtered.created_at END DESC,
    CASE WHEN p_status = 'completed' THEN filtered.id END DESC
  ), '[]'::jsonb)
  INTO v_items
  FROM filtered;

  RETURN pg_catalog.jsonb_build_object(
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0
      ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$;

COMMENT ON FUNCTION public.get_branch_admin_orders(text,text,text,text,integer) IS
  'Returns branch-safe paginated orders, oldest-first for active work and recent-first for completed history, with authoritative order lane and current queue-position projection.';

REVOKE ALL ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer)
  TO authenticated;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres
  GRANTED BY postgres;

NOTIFY pgrst, 'reload schema';
