BEGIN;
CREATE TEMP TABLE mr08_proc_before ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid IN ('public.get_branch_admin_dashboard()'::regprocedure,'public.get_branch_admin_order_detail(uuid)'::regprocedure,'public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure,'public.get_registered_customer_orders()'::regprocedure,'public.get_branch_book_binding_queue()'::regprocedure,'public.get_branch_bw_print_queue()'::regprocedure,'public.get_branch_colored_print_queue()'::regprocedure,'public.get_branch_photo_print_queue()'::regprocedure,'public.get_branch_standard_operations_workspace()'::regprocedure,'public.get_branch_standard_processing_capacity()'::regprocedure);
CREATE TEMP TABLE mr08_memberships_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_admin_dashboard()'::regprocedure),chr(13),''))<>'15023cef82d24fac2f62ad6531491779' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_admin_dashboard()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_result jsonb;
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
    RAISE EXCEPTION 'SwiftPress Dashboard requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_schedule := public.get_branch_standard_queue_schedule();

  WITH branch_orders AS (
    SELECT order_record.*
    FROM public.orders AS order_record
    WHERE order_record.closed_at IS NULL AND order_record.branch_id = v_branch_id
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

  IF EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_result->'recent_active_orders') AS o
    WHERE o->>'status' = 'confirmed' AND o->>'queue_lane' = 'standard'
      AND (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
        WHERE s->>'order_id' = o->>'id' AND s->>'service_code' = o->>'service_code'
          AND s->>'order_type' = o->>'order_type') <> 1) THEN
    RAISE EXCEPTION 'SwiftPress Dashboard Standard schedule is inconsistent' USING ERRCODE = '22023';
  END IF;
  RETURN v_result || pg_catalog.jsonb_build_object(
    'standard_queue_contract_version', 1, 'standard_queue', v_schedule);
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_admin_order_detail(uuid)'::regprocedure),chr(13),''))<>'3ff466f242e2a868489f4df30d6712bb' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_admin_order_detail(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_result jsonb;
  v_schedule jsonb;
  v_item jsonb;
  v_matches integer;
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
    'status', order_record.status, 'closed_at',order_record.closed_at,
    'service_code', order_record.service_code,
    'queue_lane', order_record.queue_lane,
    'queue_position', queue_record.position,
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
  LEFT JOIN public.queue_entries AS queue_record
    ON queue_record.order_id = order_record.id
   AND queue_record.branch_id = order_record.branch_id
   AND queue_record.removed_at IS NULL
  WHERE order_record.id = p_order_id AND order_record.branch_id = v_branch_id;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE = 'P0002';
  END IF;

  IF v_result->>'closed_at' IS NULL AND v_result->>'status' = 'confirmed' AND v_result->>'queue_lane' = 'standard' THEN
    v_schedule := public.get_branch_standard_queue_schedule();
    SELECT pg_catalog.count(*) INTO v_matches
    FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
    WHERE s->>'order_id' = p_order_id::text AND s->>'service_code' = v_result->>'service_code'
      AND s->>'order_type' = v_result->>'order_type';
    IF v_matches <> 1 THEN
      RAISE EXCEPTION 'SwiftPress Order Details Standard schedule is inconsistent' USING ERRCODE = '22023';
    END IF;
    SELECT s INTO v_item FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
      WHERE s->>'order_id' = p_order_id::text;
  END IF;
  RETURN v_result || pg_catalog.jsonb_build_object(
    'standard_queue_contract_version', 1, 'standard_queue', v_item);
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure),chr(13),''))<>'01c6a08a7c7c4c565f3013618dab7806' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_admin_orders(p_status text DEFAULT 'pending'::text, p_service text DEFAULT NULL::text, p_order_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_page integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
    -- Check eligible membership before pagination so a missing mapping cannot be hidden on another page.
    IF EXISTS (SELECT 1 FROM public.orders AS o
      WHERE o.branch_id = v_branch_id AND o.status = 'confirmed' AND o.closed_at IS NULL AND o.queue_lane = 'standard'
        AND (p_service IS NULL OR o.service_code = p_service)
        AND (p_order_type IS NULL OR o.order_type::text = p_order_type)
        AND (v_search IS NULL
          OR pg_catalog.strpos(pg_catalog.lower(o.order_reference), pg_catalog.lower(v_search)) > 0
          OR pg_catalog.strpos(pg_catalog.lower(o.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
        AND (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
          WHERE s->>'order_id' = o.id::text AND s->>'service_code' = o.service_code
            AND s->>'order_type' = o.order_type::text) <> 1) THEN
      RAISE EXCEPTION 'SwiftPress Orders Standard schedule is inconsistent' USING ERRCODE = '22023';
    END IF;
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
    'status', filtered.status, 'closed_at',filtered.closed_at,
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
    'standard_queue_contract_version', 1,
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0
      ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_registered_customer_orders()'::regprocedure),chr(13),''))<>'862a52b767e8822d6773582bda2c4158' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_registered_customer_orders()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION
      'SwiftPress orders require an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', order_record.id,
        'order_reference', order_record.order_reference,
        'service_display_name', order_record.service_display_name_snapshot,
        'branch_name', branch_record.name,
        'status', order_record.status, 'closed_at',order_record.closed_at,
        'bulk_eligible',public.swiftpress_bulk_eligible(order_record.order_type,order_record.service_code,order_record.quantity),
        'total_amount', order_record.total_amount,
        'total_pages', order_record.total_pages,
        'created_at', order_record.created_at,
        'earliest_ready_at', estimate_record.earliest_ready_at,
        'estimate_status', estimate_record.status
      )
      ORDER BY order_record.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record
    ON branch_record.id = order_record.branch_id
  LEFT JOIN public.order_estimates AS estimate_record
    ON estimate_record.order_id = order_record.id
  WHERE order_record.customer_id = public.current_profile_id()
    AND order_record.order_type = 'registered';

  RETURN v_result;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_book_binding_queue()'::regprocedure),chr(13),''))<>'1648c08c342b75c0adc5391cacc92b77' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_book_binding_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', order_record.id,
    'order_reference', order_record.order_reference,
    'customer_name', order_record.customer_display_name_snapshot,
    'status', order_record.status,
    'quantity', order_record.quantity,
    'total_pages', order_record.total_pages,
    'position', queue_record.position,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'earliest_ready_at', estimate_record.earliest_ready_at
  ) ORDER BY
    CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,
    queue_record.position NULLS FIRST), '[]'::jsonb)
  INTO v_result
  FROM public.orders AS order_record
  LEFT JOIN public.queue_entries AS queue_record
    ON queue_record.order_id = order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  WHERE order_record.closed_at IS NULL AND order_record.branch_id = v_branch_id
    AND order_record.service_code = 'book_binding'
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN ('confirmed', 'processing', 'ready_for_claiming');

  RETURN v_result;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_bw_print_queue()'::regprocedure),chr(13),''))<>'7a94ad4e3a4ad8f120c675d015c265b0' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_bw_print_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', order_record.id, 'order_reference', order_record.order_reference,
    'customer_name', order_record.customer_display_name_snapshot,
    'status', order_record.status, 'quantity', order_record.quantity,
    'total_pages', order_record.total_pages,
    'printable_pages', CASE WHEN counts.source_pages = order_record.total_pages THEN counts.printable_pages ELSE NULL END,
    'blank_pages', CASE WHEN counts.source_pages = order_record.total_pages THEN counts.blank_pages ELSE NULL END,
    'paper_size', order_record.paper_size, 'position', queue_record.position,
    'earliest_ready_at', estimate_record.earliest_ready_at
  ) ORDER BY CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,
    queue_record.position NULLS FIRST), '[]'::jsonb)
  INTO v_result
  FROM public.orders AS order_record
  LEFT JOIN public.queue_entries AS queue_record
    ON queue_record.order_id = order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  LEFT JOIN LATERAL public.swiftpress_bw_snapshot_production_counts(order_record.pricing_snapshot) AS counts ON true
  WHERE order_record.closed_at IS NULL AND order_record.branch_id = v_branch_id AND order_record.service_code = 'bw_print'
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN ('confirmed', 'processing', 'ready_for_claiming');
  RETURN v_result;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_colored_print_queue()'::regprocedure),chr(13),''))<>'2b58779fcc7b36414f4ea038345b6534' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_colored_print_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch uuid;
  v_result jsonb;
BEGIN
  v_branch := public.current_branch_id();

  IF v_branch IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', o.id,
        'order_reference', o.order_reference,
        'customer_name', o.customer_display_name_snapshot,
        'status', o.status,
        'quantity', o.quantity,
        'total_pages', o.total_pages,
        'printable_pages',
          CASE
            WHEN o.pricing_snapshot->'source_pages_per_copy'
                 = pg_catalog.to_jsonb(o.total_pages)
            THEN (o.pricing_snapshot->>'printable_pages_per_copy')::integer
            ELSE NULL
          END,
        'blank_pages',
          CASE
            WHEN o.pricing_snapshot->'source_pages_per_copy'
                 = pg_catalog.to_jsonb(o.total_pages)
            THEN (o.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer
            ELSE NULL
          END,
        'paper_size', o.paper_size,
        'paper_stock_display_name',
          o.pricing_snapshot->>'paper_stock_display_name',
        'position', q.position,
        'earliest_ready_at', e.earliest_ready_at
      )
      ORDER BY
        CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,
        q.position NULLS FIRST
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.orders AS o
  LEFT JOIN public.queue_entries AS q
    ON q.order_id = o.id
   AND q.removed_at IS NULL
  LEFT JOIN public.order_estimates AS e
    ON e.order_id = o.id
  WHERE o.closed_at IS NULL AND o.branch_id = v_branch
    AND o.service_code = 'colored_print'
    AND o.queue_lane = 'standard'
    AND o.status IN ('confirmed', 'processing', 'ready_for_claiming');

  RETURN v_result;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_photo_print_queue()'::regprocedure),chr(13),''))<>'450ac4388abb8886fc389440ca0fe269' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_photo_print_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_branch uuid; v_result jsonb;
BEGIN
  v_branch:=public.current_branch_id();
  IF v_branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id',o.id,'order_reference',o.order_reference,'customer_name',o.customer_display_name_snapshot,
    'status',o.status,'quantity',o.quantity,'position',q.position,'earliest_ready_at',e.earliest_ready_at,
    'photo_configuration',o.pricing_snapshot->'photo_configuration',
    'file', (SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name)
      FROM public.order_files AS f WHERE f.order_id=o.id AND f.deleted_at IS NULL LIMIT 1)
  ) ORDER BY CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,q.position NULLS FIRST),'[]'::jsonb)
  INTO v_result FROM public.orders AS o
  LEFT JOIN public.queue_entries AS q ON q.order_id=o.id AND q.removed_at IS NULL
  LEFT JOIN public.order_estimates AS e ON e.order_id=o.id
  WHERE o.closed_at IS NULL AND o.branch_id=v_branch AND o.service_code='photo_print' AND o.queue_lane='standard'
    AND o.status IN('confirmed','processing','ready_for_claiming');
  RETURN v_result;
END;$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_standard_operations_workspace()'::regprocedure),chr(13),''))<>'391acd988f2854d8bbd45b0e629cd86f' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_standard_operations_workspace()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_schedule jsonb;
  v_orders jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL OR v_branch_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.branches WHERE id = v_branch_id AND is_active = true) THEN
    RAISE EXCEPTION 'SwiftPress Standard workspace requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  -- Both this STABLE function and its STABLE nested reader use the calling statement snapshot.
  v_schedule := public.get_branch_standard_queue_schedule();

  WITH active_orders AS MATERIALIZED (
    SELECT o.* FROM public.orders AS o
    WHERE o.closed_at IS NULL AND o.branch_id = v_branch_id AND o.queue_lane = 'standard'
      AND o.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND o.status IN ('confirmed','processing','ready_for_claiming')
  ), bw_counts AS MATERIALIZED (
    SELECT o.id, c.source_pages, c.printable_pages, c.blank_pages
    FROM active_orders AS o
    LEFT JOIN LATERAL public.swiftpress_bw_snapshot_production_counts(o.pricing_snapshot) AS c ON true
    WHERE o.service_code = 'bw_print'
  ), schedule_items AS (
    SELECT item FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS item
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', o.id, 'order_reference', o.order_reference,
    'customer_name', o.customer_display_name_snapshot, 'order_type', o.order_type,
    'service_code', o.service_code, 'status', o.status, 'quantity', o.quantity,
    'total_pages', o.total_pages,
    'printable_pages', CASE
      WHEN o.service_code = 'bw_print' AND c.source_pages = o.total_pages THEN c.printable_pages
      WHEN o.service_code = 'colored_print'
        AND o.pricing_snapshot->'source_pages_per_copy' = pg_catalog.to_jsonb(o.total_pages)
        THEN (o.pricing_snapshot->>'printable_pages_per_copy')::integer END,
    'blank_pages', CASE
      WHEN o.service_code = 'bw_print' AND c.source_pages = o.total_pages THEN c.blank_pages
      WHEN o.service_code = 'colored_print'
        AND o.pricing_snapshot->'source_pages_per_copy' = pg_catalog.to_jsonb(o.total_pages)
        THEN (o.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer END,
    'paper_size', o.paper_size,
    'paper_stock_display_name', o.pricing_snapshot->>'paper_stock_display_name',
    'position', CASE WHEN o.status = 'confirmed' THEN (s.item->>'effective_position')::integer END,
    'earliest_ready_at', e.earliest_ready_at, 'created_at', o.created_at,
    'finishing_items', COALESCE(o.pricing_snapshot->'finishing_items', '[]'::jsonb),
    'standard_queue', CASE WHEN o.status = 'confirmed' THEN s.item END
  ) ORDER BY CASE o.service_code WHEN 'bw_print' THEN 0 WHEN 'colored_print' THEN 1
      WHEN 'book_binding' THEN 2 ELSE 3 END,
    CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,
    (s.item->>'effective_position')::integer NULLS FIRST, o.created_at, o.id), '[]'::jsonb)
  INTO v_orders
  FROM active_orders AS o
  LEFT JOIN bw_counts AS c ON c.id = o.id
  LEFT JOIN public.order_estimates AS e ON e.order_id = o.id
  LEFT JOIN schedule_items AS s ON s.item->>'order_id' = o.id::text AND o.status = 'confirmed';

  IF EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_orders) AS o
      GROUP BY o->>'id' HAVING pg_catalog.count(*) <> 1)
     OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_orders) AS o
       WHERE o->>'status' = 'confirmed' AND
         (o->'standard_queue' = 'null'::jsonb
          OR o->'standard_queue'->>'service_code' IS DISTINCT FROM o->>'service_code'
          OR o->'standard_queue'->>'order_type' IS DISTINCT FROM o->>'order_type'))
     OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
       WHERE (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(v_orders) AS o
         WHERE o->>'id' = s->>'order_id' AND o->>'status' = 'confirmed') <> 1)
     OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_orders) AS o
       WHERE pg_catalog.jsonb_typeof(o->'finishing_items') IS DISTINCT FROM 'array'
         OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(
           CASE WHEN pg_catalog.jsonb_typeof(o->'finishing_items') = 'array'
             THEN o->'finishing_items' ELSE '[]'::jsonb END) AS f
           WHERE pg_catalog.jsonb_typeof(f) IS DISTINCT FROM 'object')) THEN
    RAISE EXCEPTION 'SwiftPress Standard workspace membership or locked finishing is inconsistent'
      USING ERRCODE = '22023';
  END IF;

  RETURN pg_catalog.jsonb_build_object('contract_version', 1, 'schedule', v_schedule, 'orders', v_orders);
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE postgres;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_standard_processing_capacity()'::regprocedure),chr(13),''))<>'5c9cb44c35192f22fd721cbbee0ea831' THEN RAISE EXCEPTION 'Unexpected protected projection baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_standard_processing_capacity()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_in_use integer;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard Operations requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id
    AND branch_record.is_active = true;

  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard Operations requires an active branch'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_in_use
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing' AND order_record.closed_at IS NULL;

  RETURN pg_catalog.jsonb_build_object('capacity', v_capacity, 'in_use', v_in_use);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF EXISTS(SELECT 1 FROM mr08_proc_before b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM mr08_memberships_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_memberships_before)) THEN RAISE EXCEPTION 'MR-08 projection metadata or authority changed' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
