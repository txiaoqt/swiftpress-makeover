BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_order_duration_seconds_before_photo(p_order_id uuid)
RETURNS integer
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_setup integer;
  v_unit integer;
  v_finishing integer := 0;
  v_source integer;
  v_production integer;
  v_blank integer;
  v_black numeric;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id;
  IF NOT FOUND OR v_order.queue_lane <> 'standard' THEN RETURN NULL; END IF;

  IF v_order.service_code = 'bw_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.physical_black_coverage_pct
    INTO v_source, v_production, v_blank, v_black
    FROM public.swiftpress_bw_snapshot_production_counts(v_order.pricing_snapshot) AS counts;
    IF v_production IS NULL OR v_production <= 0
       OR v_source IS DISTINCT FROM v_order.total_pages
       OR v_order.pricing_snapshot->>'copies' IS DISTINCT FROM v_order.quantity::text THEN
      RETURN NULL;
    END IF;
  ELSIF v_order.service_code = 'colored_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages
    INTO v_source, v_production, v_blank
    FROM public.swiftpress_colored_snapshot_production_counts(v_order.pricing_snapshot) AS counts;
    IF v_production IS NULL OR v_production <= 0
       OR v_source IS DISTINCT FROM v_order.total_pages
       OR v_order.pricing_snapshot->>'branch_id' IS DISTINCT FROM v_order.branch_id::text
       OR v_order.pricing_snapshot->>'paper_size' IS DISTINCT FROM v_order.paper_size::text
       OR v_order.pricing_snapshot->>'copies' IS DISTINCT FROM v_order.quantity::text
       OR v_order.pricing_snapshot->>'locked_total_amount' IS DISTINCT FROM v_order.total_amount::text THEN
      RETURN NULL;
    END IF;
  ELSE
    v_production := v_order.total_pages;
  END IF;

  SELECT maximum_duration_seconds INTO v_setup
  FROM public.etc_baselines
  WHERE is_active AND baseline_type = 'service_setup'
    AND service_code = v_order.service_code AND queue_lane = 'standard'
    AND calculation_mode = 'queue_based' AND calculation_basis = 'per_order'
    AND (branch_id = v_order.branch_id OR branch_id IS NULL)
  ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;

  SELECT maximum_duration_seconds INTO v_unit
  FROM public.etc_baselines
  WHERE is_active AND baseline_type = 'service_per_page'
    AND service_code = v_order.service_code AND queue_lane = 'standard'
    AND calculation_mode = 'queue_based'
    AND calculation_basis IN ('per_page', 'per_piece')
    AND (branch_id = v_order.branch_id OR branch_id IS NULL)
  ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;

  IF v_setup IS NULL OR v_unit IS NULL OR v_production IS NULL THEN RETURN NULL; END IF;

  IF v_order.service_code = 'bw_print' THEN
    SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis
      WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
      WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds * CASE
        WHEN finishing_record.finishing_code = 'lamination' AND EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'page_analyses') AS page(value)
          WHERE page.value->>'file_id' = finishing_record.target_file_id
            AND (page.value->>'page_number')::integer = finishing_record.target_page_number
            AND page.value->'analysis_payload'->>'is_blank' = 'false'
        ) THEN finishing_record.quantity
        WHEN finishing_record.finishing_code <> 'lamination' THEN finishing_record.quantity
        ELSE 0
      END
      ELSE 0 END), 0)::integer
    INTO v_finishing
    FROM pg_catalog.jsonb_to_recordset(v_order.pricing_snapshot->'finishing_items') AS finishing_record(
      finishing_code text, target_file_id text, target_page_number integer, quantity integer
    )
    JOIN LATERAL (
      SELECT * FROM public.etc_baselines
      WHERE is_active AND baseline_type = 'finishing'
        AND finishing_code::text = finishing_record.finishing_code
        AND queue_lane = 'standard' AND calculation_mode = 'queue_based'
        AND (branch_id = v_order.branch_id OR branch_id IS NULL)
      ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1
    ) AS baseline_record ON true;
  ELSE
    SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis
      WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
      WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds * finishing_record.quantity
      ELSE 0 END), 0)::integer
    INTO v_finishing
    FROM public.submission_finishing_items AS finishing_record
    JOIN LATERAL (
      SELECT * FROM public.etc_baselines
      WHERE is_active AND baseline_type = 'finishing'
        AND finishing_code = finishing_record.finishing_code
        AND queue_lane = 'standard' AND calculation_mode = 'queue_based'
        AND (branch_id = v_order.branch_id OR branch_id IS NULL)
      ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1
    ) AS baseline_record ON true
    WHERE finishing_record.submission_id = v_order.submission_id;
  END IF;

  RETURN v_setup + (v_unit * v_production * v_order.quantity) + v_finishing;
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_order_duration_seconds_before_photo(uuid)
FROM PUBLIC, anon, authenticated, service_role;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
