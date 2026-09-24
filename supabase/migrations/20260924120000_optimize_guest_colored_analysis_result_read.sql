BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.get_guest_colored_print_analysis_results(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_guest_context jsonb;
  v_guest_branch_id uuid;
  v_file_count integer;
  v_invalid boolean;
  v_files jsonb;
BEGIN
  v_guest_context := public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_guest_context->>'branch_id')::uuid;

  PERFORM 1
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.branch_id = v_guest_branch_id
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest Colored analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  WITH file_set AS MATERIALIZED (
    SELECT
      file_record.id AS file_id,
      file_record.file_sequence,
      file_record.original_file_name,
      file_record.validation_status,
      file_record.page_count AS validated_page_count,
      analysis_record.id AS analysis_id,
      analysis_record.status AS analysis_status,
      analysis_record.engine_version,
      analysis_record.total_pages,
      analysis_record.summary
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
     AND analysis_record.service_code = 'colored_print'
    WHERE file_record.submission_id = p_submission_id
      AND file_record.order_id IS NULL
      AND file_record.deleted_at IS NULL
  ),
  page_aggregate AS MATERIALIZED (
    SELECT
      page_record.file_analysis_id,
      pg_catalog.count(*)::integer AS page_row_count,
      pg_catalog.count(DISTINCT page_record.page_number)::integer AS distinct_page_count,
      pg_catalog.min(page_record.page_number) AS minimum_page_number,
      pg_catalog.max(page_record.page_number) AS maximum_page_number,
      pg_catalog.bool_or(
        page_record.analysis_payload->>'algorithm_version'
          IS DISTINCT FROM 'colored-printable-color-v5'
        OR page_record.analysis_payload->>'page_classification' IS NULL
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.coverage_tier_id IS NULL
        OR page_record.black_coverage_pct IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')
          IS DISTINCT FROM 'boolean'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')
          IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'colored_pricing_coverage_pct')
          IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'colored_pricing_coverage_pct')
            IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state' IS NULL
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR page_record.analysis_payload->>'pricing_family'
          IS DISTINCT FROM CASE page_record.analysis_payload->>'page_classification'
            WHEN 'BLANK' THEN 'blank'
            WHEN 'MONOCHROME' THEN 'bw'
            ELSE 'colored'
          END
        OR (
          page_record.analysis_payload->>'page_classification' = 'BLANK'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'true'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state' IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only' IS DISTINCT FROM 'false'
          )
        )
      ) AS has_invalid_page,
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'page_number', page_record.page_number,
          'tier_code_snapshot', page_record.tier_code_snapshot,
          'tier_name_snapshot', page_record.tier_name_snapshot,
          'has_graphic', page_record.has_graphic,
          'black_coverage_pct', page_record.black_coverage_pct,
          'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
          'is_blank', page_record.analysis_payload->'is_blank',
          'page_classification', page_record.analysis_payload->>'page_classification',
          'commercial_coverage_pct', page_record.analysis_payload->'commercial_coverage_pct',
          'pricing_family', page_record.analysis_payload->>'pricing_family'
        ) ORDER BY page_record.page_number
      ) AS pages
    FROM public.file_page_analyses AS page_record
    JOIN file_set ON file_set.analysis_id = page_record.file_analysis_id
    GROUP BY page_record.file_analysis_id
  ),
  evaluated AS MATERIALIZED (
    SELECT file_set.*, page_aggregate.*
    FROM file_set
    LEFT JOIN page_aggregate
      ON page_aggregate.file_analysis_id = file_set.analysis_id
  )
  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      validation_status IS DISTINCT FROM 'valid'
      OR validated_page_count IS NULL
      OR validated_page_count <= 0
      OR analysis_id IS NULL
      OR analysis_status IS DISTINCT FROM 'completed'
      OR engine_version IS NULL
      OR pg_catalog.btrim(engine_version) = ''
      OR total_pages IS DISTINCT FROM validated_page_count
      OR summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
      OR page_row_count IS DISTINCT FROM total_pages
      OR distinct_page_count IS DISTINCT FROM total_pages
      OR minimum_page_number IS DISTINCT FROM 1
      OR maximum_page_number IS DISTINCT FROM total_pages
      OR has_invalid_page IS DISTINCT FROM false
    ), false),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_id,
        'file_sequence', file_sequence,
        'original_file_name', original_file_name,
        'validation_status', validation_status,
        'analysis', pg_catalog.jsonb_build_object(
          'status', analysis_status,
          'total_pages', total_pages,
          'pages', COALESCE(pages, '[]'::jsonb)
        )
      ) ORDER BY file_sequence
    )
  INTO v_file_count, v_invalid, v_files
  FROM evaluated;

  IF v_file_count = 0 OR v_invalid THEN
    RAISE EXCEPTION 'SwiftPress Guest Colored analysis results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', p_submission_id,
    'service_code', 'colored_print',
    'files', COALESCE(v_files, '[]'::jsonb)
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
TO service_role;

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

NOTIFY pgrst, 'reload schema';

COMMIT;
