BEGIN;
-- Expose canonical lane and active persisted position to the existing protected detail reader.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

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

  RETURN v_result;
END;
$function$;

COMMENT ON FUNCTION public.get_branch_admin_order_detail(uuid) IS
  'Returns assigned-branch order detail with canonical queue lane and active persisted queue position; effective Standard production priority comes from the protected Standard schedule.';
REVOKE ALL ON FUNCTION public.get_branch_admin_order_detail(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_order_detail(uuid) TO authenticated;
RESET ROLE;
ALTER FUNCTION public.get_branch_admin_order_detail(uuid)
  OWNER TO swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
NOTIFY pgrst, 'reload schema';
COMMIT;
