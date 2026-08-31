-- Keep the staff queue on persisted paid-order facts. Recomputing these counts
-- through the analysis tables invokes their contextual RLS policies for every
-- page and can exceed the authenticated statement timeout under local load.

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_branch_colored_print_queue()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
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
  WHERE o.branch_id = v_branch
    AND o.service_code = 'colored_print'
    AND o.queue_lane = 'standard'
    AND o.status IN ('confirmed', 'processing', 'ready_for_claiming');

  RETURN v_result;
END;
$function$;

RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION public.get_branch_colored_print_queue()
FROM PUBLIC, anon, service_role;

GRANT EXECUTE ON FUNCTION public.get_branch_colored_print_queue()
TO authenticated;
