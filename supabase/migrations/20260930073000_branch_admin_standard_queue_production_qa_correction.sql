-- Additive production QA correction: collision-safe Standard normalization and queue-ordered Confirmed pagination.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_start_next_standard_order(
  p_order_id uuid,
  p_service_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_processing integer;
  v_expected_order_id uuid;
  v_queue_row record;
  v_next_position integer;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR p_service_code NOT IN ('bw_print','colored_print','book_binding','photo_print') THEN
    RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
  );

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id
    AND branch_record.is_active = true;

  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_processing
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing';

  IF v_processing >= v_capacity THEN
    RAISE EXCEPTION 'SwiftPress Standard production capacity is full'
      USING ERRCODE = '55000';
  END IF;

  IF public.swiftpress_standard_lane_requires_registered(v_branch_id) THEN
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed'
      AND order_record.order_type = 'registered'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY queue_record.position, queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  ELSE
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY
      CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
      queue_record.position,
      queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  END IF;

  IF v_expected_order_id IS NULL OR v_expected_order_id <> p_order_id THEN
    RAISE EXCEPTION 'Only the next eligible Standard order may start Processing'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.orders AS order_record
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = v_branch_id
    AND order_record.service_code = p_service_code
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'confirmed'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Standard order is unavailable' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.orders
  SET status = 'processing', processing_started_at = v_now
  WHERE id = p_order_id;

  INSERT INTO public.order_status_history (
    order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
  ) VALUES (
    p_order_id, 'confirmed', 'processing', 'admin',
    public.current_profile_id(), 'Production started', v_now
  );

  UPDATE public.queue_entries
  SET removed_at = v_now, removal_reason = 'processing_started'
  WHERE order_id = p_order_id AND removed_at IS NULL;

  -- Ascending, row-at-a-time assignment only enters an already vacant position.
  -- The branch Standard advisory transaction lock above serializes lane mutation.
  v_next_position := 0;
  FOR v_queue_row IN
    SELECT queue_record.id, queue_record.position
    FROM public.queue_entries AS queue_record
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
    ORDER BY queue_record.position, queue_record.id
  LOOP
    v_next_position := v_next_position + 1;
    IF v_queue_row.position <> v_next_position THEN
      UPDATE public.queue_entries AS queue_record
      SET position = v_next_position
      WHERE queue_record.id = v_queue_row.id;
    END IF;
  END LOOP;

  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'processing'
  );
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
  v_schedule jsonb;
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

  IF p_status = 'confirmed' THEN
    v_schedule := public.get_branch_standard_queue_schedule();
  END IF;

  WITH schedule_positions AS (
    SELECT (item->>'order_id')::uuid AS order_id,
      (item->>'effective_position')::integer AS effective_position
    FROM pg_catalog.jsonb_array_elements(
      COALESCE(v_schedule->'items', '[]'::jsonb)
    ) AS item
  ), filtered AS (
    SELECT order_record.*,
      CASE WHEN p_status = 'confirmed' AND order_record.queue_lane = 'standard'
        THEN schedule_position.effective_position
        ELSE queue_record.position END AS active_queue_position,
      CASE WHEN order_record.queue_lane = 'standard' THEN 0
        WHEN order_record.queue_lane = 'tarpaulin' THEN 1 ELSE 2 END AS lane_sort
    FROM public.orders AS order_record
    LEFT JOIN public.queue_entries AS queue_record
      ON queue_record.order_id = order_record.id
     AND queue_record.branch_id = v_branch_id
     AND queue_record.removed_at IS NULL
    LEFT JOIN schedule_positions AS schedule_position
      ON schedule_position.order_id = order_record.id
    WHERE order_record.branch_id = v_branch_id
      AND order_record.status::text = p_status
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
    ORDER BY
      CASE WHEN p_status = 'confirmed' THEN
        CASE WHEN order_record.queue_lane = 'standard' THEN 0
          WHEN order_record.queue_lane = 'tarpaulin' THEN 1 ELSE 2 END END ASC,
      CASE WHEN p_status = 'confirmed' THEN
        CASE WHEN order_record.queue_lane = 'standard' THEN schedule_position.effective_position
          ELSE queue_record.position END END ASC NULLS LAST,
      CASE WHEN p_status = 'confirmed' THEN order_record.id END ASC,
      CASE WHEN p_status NOT IN ('confirmed','completed') THEN order_record.created_at END ASC,
      CASE WHEN p_status NOT IN ('confirmed','completed') THEN order_record.id END ASC,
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
    CASE WHEN p_status = 'confirmed' THEN filtered.lane_sort END ASC,
    CASE WHEN p_status = 'confirmed' THEN filtered.active_queue_position END ASC NULLS LAST,
    CASE WHEN p_status = 'confirmed' THEN filtered.id END ASC,
    CASE WHEN p_status NOT IN ('confirmed','completed') THEN filtered.created_at END ASC,
    CASE WHEN p_status NOT IN ('confirmed','completed') THEN filtered.id END ASC,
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
  'Returns branch-safe paginated orders, effective lane queue order before pagination for Confirmed work, oldest-first for other active work, and recent-first for completed history.';

REVOKE ALL ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_orders(text, text, text, text, integer)
  TO authenticated;

RESET ROLE;
ALTER FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_branch_admin_orders(text,text,text,text,integer)
  OWNER TO swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
NOTIFY pgrst, 'reload schema';
