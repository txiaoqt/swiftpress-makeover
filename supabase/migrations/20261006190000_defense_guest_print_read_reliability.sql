BEGIN;

-- Self-granted temporary SET authority preserves Supabase ADMIN-only memberships.

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.get_guest_bw_print_analysis_results(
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
  v_guest_context :=
    public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_guest_context->>'branch_id')::uuid;

  PERFORM 1
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'bw_print'
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.branch_id = v_guest_branch_id
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest B&W analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  -- file_analyses_file_key guarantees at most one analysis per file.
  WITH file_set AS MATERIALIZED (
    SELECT file_record.id AS file_id, file_record.file_sequence,
      file_record.original_file_name, file_record.validation_status,
      file_record.page_count AS validated_page_count,
      analysis_record.id AS analysis_id, analysis_record.status AS analysis_status,
      analysis_record.engine_version, analysis_record.total_pages, analysis_record.summary
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id AND analysis_record.service_code = 'bw_print'
    WHERE file_record.submission_id = p_submission_id
      AND file_record.order_id IS NULL AND file_record.deleted_at IS NULL
  ),
  page_aggregate AS MATERIALIZED (
    SELECT page_record.file_analysis_id,
      pg_catalog.count(*)::integer AS page_row_count,
      pg_catalog.count(DISTINCT page_record.page_number)::integer AS distinct_page_count,
      pg_catalog.min(page_record.page_number) AS minimum_page_number,
      pg_catalog.max(page_record.page_number) AS maximum_page_number,
      pg_catalog.bool_or(
        tier_record.id IS NULL
            OR page_record.black_coverage_pct IS NULL
            OR page_record.analysis_payload->>'algorithm_version'
              IS DISTINCT FROM 'bw-printable-visual-v8'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'is_blank'
            ) IS DISTINCT FROM 'boolean'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'commercial_coverage_pct'
            ) IS DISTINCT FROM 'number'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'visual_content_union_pct'
            ) IS DISTINCT FROM 'number'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'visual_only'
            ) IS DISTINCT FROM 'boolean'
            OR page_record.analysis_payload->>'visual_content_state' IS NULL
            OR page_record.analysis_payload->>'visual_content_state'
              NOT IN ('DETECTED', 'NOT_DETECTED')
            OR page_record.analysis_payload->>'logo_state' IS NULL
            OR page_record.analysis_payload->>'logo_state'
              NOT IN ('DETECTED', 'NOT_DETECTED', 'UNCERTAIN')
            OR (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') = 'number' THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric END)
              NOT BETWEEN 0 AND 100
            OR (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') = 'number' THEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric END)
              NOT BETWEEN 0 AND 100
            OR (
              page_record.analysis_payload->>'is_blank' = 'true'
              AND (
                tier_record.tier_code <> 'bw_blank'
                OR tier_record.trigger_type <> 'blank_content'
                OR (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') = 'number' THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric END) <> 0
                OR (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') = 'number' THEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric END) <> 0
                OR page_record.analysis_payload->>'visual_only' <> 'false'
                OR page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
                OR page_record.analysis_payload->>'logo_state' <> 'NOT_DETECTED'
              )
            )
            OR (
              page_record.analysis_payload->>'is_blank' = 'false'
              AND (
                tier_record.tier_code NOT IN (
                  'bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole'
                )
                OR tier_record.trigger_type <> 'percentage_range'
                OR (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') = 'number' THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric END)
                  NOT BETWEEN tier_record.minimum_coverage_pct
                      AND tier_record.maximum_coverage_pct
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
              'is_blank', page_record.analysis_payload->'is_blank',
              'commercial_coverage_pct',
                page_record.analysis_payload->'commercial_coverage_pct',
              'visual_content_state',
                page_record.analysis_payload->>'visual_content_state',
              'visual_content_union_pct',
                page_record.analysis_payload->'visual_content_union_pct',
              'visual_only', page_record.analysis_payload->'visual_only',
              'logo_state', page_record.analysis_payload->>'logo_state'
            )
            ORDER BY page_record.page_number
      ) AS pages
    FROM public.file_page_analyses AS page_record
    JOIN file_set ON file_set.analysis_id = page_record.file_analysis_id
    LEFT JOIN public.coverage_tiers AS tier_record ON tier_record.id = page_record.coverage_tier_id
    GROUP BY page_record.file_analysis_id
  ),
  evaluated AS MATERIALIZED (
    SELECT file_set.*, page_aggregate.*
    FROM file_set LEFT JOIN page_aggregate ON page_aggregate.file_analysis_id = file_set.analysis_id
  )
  SELECT pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      validation_status IS DISTINCT FROM 'valid'
      OR validated_page_count IS NULL OR validated_page_count <= 0
      OR analysis_id IS NULL OR analysis_status IS DISTINCT FROM 'completed'
      OR engine_version IS NULL OR pg_catalog.btrim(engine_version) = ''
      OR total_pages IS DISTINCT FROM validated_page_count
      OR summary->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v8'
      OR page_row_count IS DISTINCT FROM total_pages
      OR distinct_page_count IS DISTINCT FROM total_pages
      OR minimum_page_number IS DISTINCT FROM 1
      OR maximum_page_number IS DISTINCT FROM total_pages
      OR has_invalid_page IS DISTINCT FROM false
    ), false),
    pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id', file_id, 'file_sequence', file_sequence,
      'original_file_name', original_file_name, 'validation_status', validation_status,
      'analysis', pg_catalog.jsonb_build_object('status', analysis_status,
        'total_pages', total_pages, 'pages', COALESCE(pages, '[]'::jsonb))
    ) ORDER BY file_sequence)
  INTO v_file_count, v_invalid, v_files FROM evaluated;

  IF v_file_count = 0 OR v_invalid THEN
    RAISE EXCEPTION 'SwiftPress Guest B&W analysis results are inconsistent' USING ERRCODE = '55000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', p_submission_id,
    'service_code', 'bw_print',
    'files', COALESCE(v_files, '[]'::jsonb)
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.get_guest_bw_print_analysis_results(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_bw_print_analysis_results(uuid,text,uuid) TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;

GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.get_bw_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;v_files integer;v_ready integer;
BEGIN
 IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'quantity',s.quantity,
  'finishing_items',COALESCE((SELECT jsonb_agg(jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.finishing_code,i.target_file_id,i.target_page_number) FROM public.submission_finishing_items i WHERE i.submission_id=s.id),'[]'::jsonb),
  'files',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
 INTO v_result FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
 AND s.branch_id=p_guest_branch_id;
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002';END IF;
 WITH file_set AS MATERIALIZED (
   SELECT f.order_id, f.validation_status, f.page_count, a.id AS analysis_id,
     a.status AS analysis_status, a.total_pages
   FROM public.order_files f LEFT JOIN public.file_analyses a
     ON a.file_id=f.id AND a.service_code='bw_print'
   WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
 ), page_aggregate AS MATERIALIZED (
   SELECT p.file_analysis_id, count(*) AS page_row_count
   FROM public.file_page_analyses p JOIN file_set f ON f.analysis_id=p.file_analysis_id
   GROUP BY p.file_analysis_id
 )
 SELECT count(*),count(*) FILTER (WHERE f.order_id IS NULL
   AND f.validation_status='valid' AND f.page_count>0 AND f.analysis_id IS NOT NULL
   AND f.analysis_status='completed' AND f.total_pages=f.page_count AND p.page_row_count=f.page_count)
 INTO v_files,v_ready FROM file_set f LEFT JOIN page_aggregate p ON p.file_analysis_id=f.analysis_id;
 IF v_files=0 OR v_ready<>v_files THEN RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';END IF;
 RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END $function$;

CREATE OR REPLACE FUNCTION public.get_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
  v_file_count integer;
  v_ready_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'quantity', submission_record.quantity,
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'finishing_code', item.finishing_code,
        'quantity', item.quantity,
        'target_file_id', item.target_file_id,
        'target_page_number', item.target_page_number
      ) ORDER BY item.finishing_code, item.target_file_id, item.target_page_number)
      FROM public.submission_finishing_items AS item
      WHERE item.submission_id = submission_record.id
    ), '[]'::jsonb),
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'page_count', file_record.page_count
      ) ORDER BY file_record.file_sequence)
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  WITH file_set AS MATERIALIZED (
    SELECT file_record.order_id, file_record.validation_status, file_record.page_count,
      file_record.canonical_sha256_hex, analysis_record.id AS analysis_id,
      analysis_record.status AS analysis_status, analysis_record.engine_version,
      analysis_record.summary, analysis_record.total_pages
    FROM public.order_files AS file_record LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id AND analysis_record.service_code = 'colored_print'
    WHERE file_record.submission_id = p_submission_id AND file_record.deleted_at IS NULL
  ), page_aggregate AS MATERIALIZED (
    SELECT page_record.file_analysis_id, pg_catalog.count(*) AS page_row_count,
      pg_catalog.bool_or(page_record.analysis_payload->>'algorithm_version'
        IS DISTINCT FROM 'colored-printable-color-v5') AS has_invalid_algorithm
    FROM public.file_page_analyses AS page_record
    JOIN file_set ON file_set.analysis_id = page_record.file_analysis_id
    GROUP BY page_record.file_analysis_id
  )
  SELECT
    pg_catalog.count(*),
    pg_catalog.count(*) FILTER (WHERE
      file_record.order_id IS NULL
      AND file_record.validation_status = 'valid'
      AND file_record.page_count > 0
      AND file_record.canonical_sha256_hex IS NOT NULL
      AND file_record.analysis_id IS NOT NULL
      AND file_record.analysis_status = 'completed'
      AND file_record.engine_version IS NOT NULL
      AND pg_catalog.btrim(file_record.engine_version) <> ''
      AND file_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
      AND file_record.total_pages = file_record.page_count
      AND page_aggregate.page_row_count = file_record.page_count
      AND page_aggregate.has_invalid_algorithm IS DISTINCT FROM true
    )
  INTO v_file_count, v_ready_count
  FROM file_set AS file_record
  LEFT JOIN page_aggregate ON page_aggregate.file_analysis_id = file_record.analysis_id;

  IF v_file_count = 0 OR v_ready_count <> v_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;
$function$;

REVOKE ALL ON FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid), public.get_colored_print_configuration_engine(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid), public.get_colored_print_configuration_engine(uuid,uuid,uuid) TO swiftpress_function_owner;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;

NOTIFY pgrst, 'reload schema';
COMMIT;
