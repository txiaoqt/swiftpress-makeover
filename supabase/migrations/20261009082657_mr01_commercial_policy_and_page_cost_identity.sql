BEGIN;

-- Forward-only MR-01 commercial provenance and authorized read-only page identity.
-- Architecture-authorized exception: one column for the existing service RLS owners.
GRANT SELECT (file_page_analysis_id)
ON public.submission_cost_items
TO swiftpress_bw_cost_owner, swiftpress_colored_cost_owner;

CREATE TEMP TABLE mr01_correction_metadata ON COMMIT DROP AS
SELECT oid,proowner,proacl,prosecdef,provolatile,proconfig,proargtypes,prorettype FROM pg_catalog.pg_proc
WHERE oid IN ('public.get_guest_bw_print_analysis_results(uuid, text, uuid)'::regprocedure,'public.get_registered_customer_bw_print_analysis_results(uuid)'::regprocedure,'public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure,'public.calculate_bw_print_cost_engine(uuid, uuid, uuid, uuid)'::regprocedure,'public.get_colored_print_cost_preview_engine(uuid, uuid, uuid, uuid)'::regprocedure,'public.get_registered_customer_colored_print_cost_preview_engine(uuid, uuid)'::regprocedure,'public.get_bw_print_cost_preview_engine(uuid, uuid, uuid, uuid)'::regprocedure);
DO $preflight$ BEGIN
  IF pg_catalog.has_schema_privilege('swiftpress_bw_cost_owner','public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_bw_cost_owner'::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'MR-01 correction temporary authority differs from baseline' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
GRANT swiftpress_bw_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
DO $preflight$ BEGIN
  IF pg_catalog.has_schema_privilege('swiftpress_colored_cost_owner','public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_colored_cost_owner'::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'MR-01 correction temporary authority differs from baseline' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
GRANT swiftpress_colored_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
DO $preflight$ BEGIN
  IF pg_catalog.has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'MR-01 correction temporary authority differs from baseline' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
DO $preflight$ BEGIN
  IF pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'MR-01 correction temporary authority differs from baseline' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
DO $preflight$ BEGIN
  IF pg_catalog.has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'MR-01 correction temporary authority differs from baseline' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;

SET LOCAL ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.get_guest_bw_print_analysis_results(p_session_id uuid, p_access_token text, p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
            OR (file_set.summary->>'algorithm_version'='bw-printable-visual-v9' AND (tier_record.service_code IS DISTINCT FROM 'bw_print' OR NOT tier_record.is_active OR page_record.black_coverage_pct NOT BETWEEN 0 AND 100 OR (page_record.analysis_payload->>'is_blank'='true' AND page_record.black_coverage_pct<>0)))
            OR page_record.black_coverage_pct IS NULL
            OR page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM file_set.summary->>'algorithm_version'
            OR (file_set.summary->>'algorithm_version'='bw-printable-visual-v9' AND (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload) IS DISTINCT FROM 'object' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'native_text_line_count') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'base_content_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'base_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'eligible_vector_content') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'ordinary_image_present') IS DISTINCT FROM 'boolean' THEN true ELSE
      (page_record.analysis_payload->>'base_content_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'base_content_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'base_content_coverage_pct')::numeric OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'commercial_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'commercial_coverage_pct')::numeric OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'visual_content_union_pct')::numeric,2) <> (page_record.analysis_payload->>'visual_content_union_pct')::numeric OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'logo_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'logo_coverage_pct')::numeric
      OR ((page_record.analysis_payload->>'visual_content_union_pct')::numeric>0 AND NOT (page_record.analysis_payload->>'ordinary_image_present')::boolean)
      OR (page_record.analysis_payload->>'native_text_line_count')::numeric < 0
      OR (page_record.analysis_payload->>'native_text_line_count')::numeric > 2147483647
      OR pg_catalog.trunc((page_record.analysis_payload->>'native_text_line_count')::numeric) <> (page_record.analysis_payload->>'native_text_line_count')::numeric
      OR page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v9'
      OR (page_record.analysis_payload ? 'commercial_tier_policy' AND page_record.analysis_payload->'commercial_tier_policy' IS DISTINCT FROM '"bw-v9-commercial-20-35-50-v1"'::jsonb)
      OR page_record.analysis_payload->>'logo_state' IS NULL OR page_record.analysis_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
      OR (page_record.analysis_payload->>'logo_state'='DETECTED') IS DISTINCT FROM ((page_record.analysis_payload->>'logo_coverage_pct')::numeric>0)
      OR page_record.analysis_payload->>'pricing_mode' IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'is_blank')::boolean THEN 'blank' WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58 THEN CASE WHEN (page_record.analysis_payload->>'eligible_vector_content')::boolean OR (page_record.analysis_payload->>'native_text_line_count')::numeric>=5 THEN 'base_and_visual' ELSE 'visual_only' END WHEN (page_record.analysis_payload->>'native_text_line_count')::numeric>0 OR (page_record.analysis_payload->>'eligible_vector_content')::boolean THEN 'base_only' WHEN (page_record.analysis_payload->>'ordinary_image_present')::boolean THEN 'base_fallback_subthreshold_image' WHEN page_record.analysis_payload->>'logo_state'='DETECTED' THEN 'base_fallback_logo_only' ELSE 'base_only' END)
      OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<8.58 THEN NULL WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<13.30 THEN 'QUARTER_VISUAL' WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<19.96 THEN 'MEDIUM_VISUAL' ELSE 'WHOLE_VISUAL' END)
      OR page_record.analysis_payload->>'visual_content_state' IS DISTINCT FROM CASE WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58 THEN 'DETECTED' ELSE 'NOT_DETECTED' END
      OR (page_record.analysis_payload->>'visual_charge_applicable')::boolean IS DISTINCT FROM ((page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58)
      OR (page_record.analysis_payload->>'base_charge_applicable')::boolean IS DISTINCT FROM (page_record.analysis_payload->>'pricing_mode' NOT IN ('blank','visual_only'))
      OR (page_record.analysis_payload->>'logo_charge_applicable')::boolean IS DISTINCT FROM
        (NOT (page_record.analysis_payload->>'is_blank')::boolean AND NOT (page_record.analysis_payload->>'visual_only')::boolean AND page_record.analysis_payload->>'logo_state'='DETECTED')
      OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'is_blank')::boolean THEN 'bw_blank' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 20 ELSE 25 END) THEN 'bw_minimum' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 35 ELSE 50 END) THEN 'bw_quarter' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 50 ELSE 75 END) THEN 'bw_half' ELSE 'bw_whole' END)
      OR (page_record.analysis_payload->>'pricing_mode' NOT LIKE 'base_fallback_%' AND
        (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> (page_record.analysis_payload->>'base_content_coverage_pct')::numeric)
      OR (page_record.analysis_payload->>'native_text_line_count'='0' AND page_record.analysis_payload->>'eligible_vector_content'='false'
        AND (page_record.analysis_payload->>'base_content_coverage_pct')::numeric<>0)
      OR (page_record.analysis_payload->>'is_blank'='true' AND (
        (page_record.analysis_payload->>'base_content_coverage_pct')::numeric<>0 OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric<>0
        OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric<>0 OR page_record.analysis_payload->>'logo_state'<>'NOT_DETECTED'
        OR page_record.analysis_payload->>'visual_only'<>'false' OR page_record.analysis_payload->>'native_text_line_count'<>'0'
        OR page_record.analysis_payload->>'eligible_vector_content'<>'false' OR page_record.analysis_payload->>'ordinary_image_present'<>'false'))
      END))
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
            OR (file_set.summary->>'algorithm_version'='bw-printable-visual-v8' AND ((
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
            )))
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
            ) || CASE WHEN page_record.analysis_payload->>'algorithm_version'='bw-printable-visual-v9' THEN pg_catalog.jsonb_build_object('algorithm_version', page_record.analysis_payload->>'algorithm_version',
                    'pricing_mode', page_record.analysis_payload->>'pricing_mode',
                    'base_content_coverage_pct', page_record.analysis_payload->'base_content_coverage_pct',
                    'native_text_line_count', page_record.analysis_payload->'native_text_line_count',
                    'base_charge_applicable', page_record.analysis_payload->'base_charge_applicable',
                    'visual_charge_applicable', page_record.analysis_payload->'visual_charge_applicable',
                    'eligible_vector_content', page_record.analysis_payload->'eligible_vector_content',
                    'ordinary_image_present', page_record.analysis_payload->'ordinary_image_present',
                    'visual_surcharge_tier', page_record.analysis_payload->>'visual_surcharge_tier',
                    'logo_charge_applicable', page_record.analysis_payload->'logo_charge_applicable') || CASE WHEN page_record.analysis_payload ? 'commercial_tier_policy' THEN pg_catalog.jsonb_build_object('commercial_tier_policy',page_record.analysis_payload->'commercial_tier_policy') ELSE '{}'::jsonb END ELSE '{}'::jsonb END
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
      OR summary->>'algorithm_version' IS NULL OR summary->>'algorithm_version' NOT IN ('bw-printable-visual-v8','bw-printable-visual-v9')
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

RESET ROLE;

SET LOCAL ROLE swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_bw_print_analysis_results(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
  v_result jsonb;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'file_id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'validation_status', file_record.validation_status,
          'analysis', CASE WHEN analysis_record.id IS NULL THEN NULL ELSE
            pg_catalog.jsonb_build_object(
              'status', analysis_record.status,
              'total_pages', analysis_record.total_pages,
              'pages', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                  pg_catalog.jsonb_build_object(
                    'page_number', page_record.page_number,
                    'tier_code_snapshot', page_record.tier_code_snapshot,
                    'tier_name_snapshot', page_record.tier_name_snapshot,
                    'has_graphic', page_record.has_graphic,
                    'black_coverage_pct', page_record.black_coverage_pct,
                    'is_blank', page_record.analysis_payload->'is_blank',
                    'commercial_coverage_pct', page_record.analysis_payload->'commercial_coverage_pct',
                    'visual_content_state', page_record.analysis_payload->>'visual_content_state',
                    'visual_content_union_pct', page_record.analysis_payload->'visual_content_union_pct',
                    'visual_only', page_record.analysis_payload->'visual_only',
                    'logo_state', page_record.analysis_payload->>'logo_state'
                  ) || CASE WHEN page_record.analysis_payload->>'algorithm_version'='bw-printable-visual-v9' THEN pg_catalog.jsonb_build_object('algorithm_version', page_record.analysis_payload->>'algorithm_version',
                    'pricing_mode', page_record.analysis_payload->>'pricing_mode',
                    'base_content_coverage_pct', page_record.analysis_payload->'base_content_coverage_pct',
                    'native_text_line_count', page_record.analysis_payload->'native_text_line_count',
                    'base_charge_applicable', page_record.analysis_payload->'base_charge_applicable',
                    'visual_charge_applicable', page_record.analysis_payload->'visual_charge_applicable',
                    'eligible_vector_content', page_record.analysis_payload->'eligible_vector_content',
                    'ordinary_image_present', page_record.analysis_payload->'ordinary_image_present',
                    'visual_surcharge_tier', page_record.analysis_payload->>'visual_surcharge_tier',
                    'logo_charge_applicable', page_record.analysis_payload->'logo_charge_applicable') || CASE WHEN page_record.analysis_payload ? 'commercial_tier_policy' THEN pg_catalog.jsonb_build_object('commercial_tier_policy',page_record.analysis_payload->'commercial_tier_policy') ELSE '{}'::jsonb END ELSE '{}'::jsonb END ORDER BY page_record.page_number
                )
                FROM public.file_page_analyses AS page_record
                WHERE page_record.file_analysis_id = analysis_record.id
              ), '[]'::jsonb)
            )
          END
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      LEFT JOIN public.file_analyses AS analysis_record
        ON analysis_record.file_id = file_record.id
       AND analysis_record.service_code = 'bw_print'
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_profile_id
    AND submission_record.service_code = 'bw_print'
    AND submission_record.order_type = 'registered'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

RESET ROLE;

SET LOCAL ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_bw_snapshot_production_counts(p_snapshot jsonb)
 RETURNS TABLE(source_pages integer, printable_pages integer, blank_pages integer, physical_black_coverage_pct numeric)
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_black numeric;
  v_page_count integer;
  v_invalid integer;
  v_file jsonb;
  v_page jsonb;
  v_payload jsonb;
  v_files jsonb;
  v_pages jsonb;
  v_algorithms jsonb;
  v_file_source integer;
  v_file_actual integer;
  v_file_printable integer;
  v_file_blank integer;
  v_file_black numeric;
  v_seen integer;
  v_sequence integer;
  v_black_value numeric;
BEGIN
  -- Historical version 4 falls through to the byte-preserved original body.
  IF p_snapshot->>'version'='5' THEN
    IF pg_catalog.jsonb_typeof(p_snapshot) IS DISTINCT FROM 'object'
      OR p_snapshot->>'service_code' IS DISTINCT FROM 'bw_print'
      OR p_snapshot->>'algorithm_version' IS NULL
      OR p_snapshot->>'algorithm_version' NOT IN ('bw-printable-visual-v9','bw-printable-visual-mixed-v8-v9')
      OR pg_catalog.jsonb_typeof(p_snapshot->'files') IS DISTINCT FROM 'array'
      OR pg_catalog.jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array'
      OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_items') IS DISTINCT FROM 'array'
      OR pg_catalog.jsonb_typeof(p_snapshot->'cost_items') IS DISTINCT FROM 'array'
      OR pg_catalog.jsonb_typeof(p_snapshot->'algorithm_versions') IS DISTINCT FROM 'array'
      OR pg_catalog.jsonb_typeof(p_snapshot->'total_pages_per_copy') IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(p_snapshot->'copies') IS DISTINCT FROM 'number' THEN RETURN; END IF;
    IF (p_snapshot->>'total_pages_per_copy')::numeric<=0
      OR pg_catalog.trunc((p_snapshot->>'total_pages_per_copy')::numeric)<>(p_snapshot->>'total_pages_per_copy')::numeric
      OR (p_snapshot->>'copies')::numeric NOT BETWEEN 1 AND 2147483647
      OR pg_catalog.trunc((p_snapshot->>'copies')::numeric)<>(p_snapshot->>'copies')::numeric THEN RETURN; END IF;
    v_source := (p_snapshot->>'total_pages_per_copy')::integer;
    v_files := p_snapshot->'files'; v_pages := p_snapshot->'page_analyses';
    IF pg_catalog.jsonb_array_length(v_files)=0 OR pg_catalog.jsonb_array_length(v_pages)<>v_source THEN RETURN; END IF;
    IF EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_files) f
      GROUP BY f->>'file_id' HAVING pg_catalog.count(*)<>1)
      OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_files) f
      GROUP BY f->>'file_sequence' HAVING pg_catalog.count(*)<>1) THEN RETURN; END IF;
    v_algorithms := CASE WHEN p_snapshot->>'algorithm_version'='bw-printable-visual-v9'
      THEN '["bw-printable-visual-v9"]'::jsonb ELSE '["bw-printable-visual-v8","bw-printable-visual-v9"]'::jsonb END;
    IF p_snapshot->>'algorithm_version'='bw-printable-visual-mixed-v8-v9' AND (
      NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_files) f WHERE f->>'algorithm_version'='bw-printable-visual-v8')
      OR NOT EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_files) f WHERE f->>'algorithm_version'='bw-printable-visual-v9')
    ) THEN RETURN; END IF;
    IF v_algorithms IS DISTINCT FROM p_snapshot->'algorithm_versions'
      OR (p_snapshot->>'algorithm_version'='bw-printable-visual-v9' AND v_algorithms<>'["bw-printable-visual-v9"]'::jsonb)
      OR (p_snapshot->>'algorithm_version'='bw-printable-visual-mixed-v8-v9' AND v_algorithms<>'["bw-printable-visual-v8","bw-printable-visual-v9"]'::jsonb) THEN RETURN; END IF;
    v_printable:=0; v_blank:=0; v_black:=0; v_seen:=0;
    FOR v_file IN SELECT value FROM pg_catalog.jsonb_array_elements(v_files) LOOP
      IF pg_catalog.jsonb_typeof(v_file) IS DISTINCT FROM 'object'
        OR v_file->>'file_id' IS NULL OR v_file->>'file_id' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
        OR pg_catalog.jsonb_typeof(v_file->'page_count') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(v_file->'file_sequence') IS DISTINCT FROM 'number'
        OR v_file->>'algorithm_version' IS NULL OR v_file->>'algorithm_version' NOT IN ('bw-printable-visual-v8','bw-printable-visual-v9')
        OR (p_snapshot->>'algorithm_version'='bw-printable-visual-v9' AND v_file->>'algorithm_version'<>'bw-printable-visual-v9') THEN RETURN; END IF;
      IF (v_file->>'page_count')::numeric<=0 OR pg_catalog.trunc((v_file->>'page_count')::numeric)<>(v_file->>'page_count')::numeric
        OR (v_file->>'file_sequence')::numeric<=0 OR pg_catalog.trunc((v_file->>'file_sequence')::numeric)<>(v_file->>'file_sequence')::numeric THEN RETURN; END IF;
      v_file_source:=(v_file->>'page_count')::integer;
      v_file_actual:=0; v_file_printable:=0; v_file_blank:=0; v_file_black:=0; v_sequence:=0;
      FOR v_page IN SELECT value FROM pg_catalog.jsonb_array_elements(v_pages)
        WHERE value->>'file_id'=v_file->>'file_id' ORDER BY (value->>'page_number')::numeric LOOP
        IF pg_catalog.jsonb_typeof(v_page) IS DISTINCT FROM 'object'
          OR pg_catalog.jsonb_typeof(v_page->'page_number') IS DISTINCT FROM 'number'
          OR pg_catalog.jsonb_typeof(v_page->'black_coverage_pct') IS DISTINCT FROM 'number'
          OR pg_catalog.jsonb_typeof(v_page->'analysis_payload') IS DISTINCT FROM 'object'
          OR pg_catalog.jsonb_typeof(v_page->'analysis_payload'->'is_blank') IS DISTINCT FROM 'boolean'
          OR v_page->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM v_file->>'algorithm_version'
          OR v_page->>'file_sequence' IS DISTINCT FROM v_file->>'file_sequence' THEN RETURN; END IF;
        v_sequence:=v_sequence+1;
        IF (v_page->>'page_number')::numeric<>v_sequence THEN RETURN; END IF;
        v_black_value:=(v_page->>'black_coverage_pct')::numeric;
        IF v_black_value NOT BETWEEN 0 AND 100 THEN RETURN; END IF;
        v_payload:=v_page->'analysis_payload';
        IF v_file->>'algorithm_version'='bw-printable-visual-v9' THEN
          IF (CASE WHEN pg_catalog.jsonb_typeof(v_payload) IS DISTINCT FROM 'object' OR pg_catalog.jsonb_typeof(v_payload->'native_text_line_count') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(v_payload->'base_content_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(v_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(v_payload->'visual_content_union_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(v_payload->'logo_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(v_payload->'is_blank') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'visual_only') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'base_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'visual_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'eligible_vector_content') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'logo_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(v_payload->'ordinary_image_present') IS DISTINCT FROM 'boolean' THEN true ELSE
      (v_payload->>'base_content_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((v_payload->>'base_content_coverage_pct')::numeric,2) <> (v_payload->>'base_content_coverage_pct')::numeric OR (v_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((v_payload->>'commercial_coverage_pct')::numeric,2) <> (v_payload->>'commercial_coverage_pct')::numeric OR (v_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((v_payload->>'visual_content_union_pct')::numeric,2) <> (v_payload->>'visual_content_union_pct')::numeric OR (v_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((v_payload->>'logo_coverage_pct')::numeric,2) <> (v_payload->>'logo_coverage_pct')::numeric
      OR ((v_payload->>'visual_content_union_pct')::numeric>0 AND NOT (v_payload->>'ordinary_image_present')::boolean)
      OR (v_payload->>'native_text_line_count')::numeric < 0
      OR (v_payload->>'native_text_line_count')::numeric > 2147483647
      OR pg_catalog.trunc((v_payload->>'native_text_line_count')::numeric) <> (v_payload->>'native_text_line_count')::numeric
      OR v_payload->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v9'
      OR (v_payload ? 'commercial_tier_policy' AND v_payload->'commercial_tier_policy' IS DISTINCT FROM '"bw-v9-commercial-20-35-50-v1"'::jsonb)
      OR v_payload->>'logo_state' IS NULL OR v_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
      OR (v_payload->>'logo_state'='DETECTED') IS DISTINCT FROM ((v_payload->>'logo_coverage_pct')::numeric>0)
      OR v_payload->>'pricing_mode' IS DISTINCT FROM (CASE WHEN (v_payload->>'is_blank')::boolean THEN 'blank' WHEN (v_payload->>'visual_content_union_pct')::numeric>=8.58 THEN CASE WHEN (v_payload->>'eligible_vector_content')::boolean OR (v_payload->>'native_text_line_count')::numeric>=5 THEN 'base_and_visual' ELSE 'visual_only' END WHEN (v_payload->>'native_text_line_count')::numeric>0 OR (v_payload->>'eligible_vector_content')::boolean THEN 'base_only' WHEN (v_payload->>'ordinary_image_present')::boolean THEN 'base_fallback_subthreshold_image' WHEN v_payload->>'logo_state'='DETECTED' THEN 'base_fallback_logo_only' ELSE 'base_only' END)
      OR v_payload->>'visual_surcharge_tier' IS DISTINCT FROM (CASE WHEN (v_payload->>'visual_content_union_pct')::numeric<8.58 THEN NULL WHEN (v_payload->>'visual_content_union_pct')::numeric<13.30 THEN 'QUARTER_VISUAL' WHEN (v_payload->>'visual_content_union_pct')::numeric<19.96 THEN 'MEDIUM_VISUAL' ELSE 'WHOLE_VISUAL' END)
      OR v_payload->>'visual_content_state' IS DISTINCT FROM CASE WHEN (v_payload->>'visual_content_union_pct')::numeric>=8.58 THEN 'DETECTED' ELSE 'NOT_DETECTED' END
      OR (v_payload->>'visual_charge_applicable')::boolean IS DISTINCT FROM ((v_payload->>'visual_content_union_pct')::numeric>=8.58)
      OR (v_payload->>'base_charge_applicable')::boolean IS DISTINCT FROM (v_payload->>'pricing_mode' NOT IN ('blank','visual_only'))
      OR (v_payload->>'logo_charge_applicable')::boolean IS DISTINCT FROM
        (NOT (v_payload->>'is_blank')::boolean AND NOT (v_payload->>'visual_only')::boolean AND v_payload->>'logo_state'='DETECTED')
      OR v_page->>'tier_code' IS DISTINCT FROM (CASE WHEN (v_payload->>'is_blank')::boolean THEN 'bw_blank' WHEN (v_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN v_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 20 ELSE 25 END) THEN 'bw_minimum' WHEN (v_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN v_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 35 ELSE 50 END) THEN 'bw_quarter' WHEN (v_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN v_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 50 ELSE 75 END) THEN 'bw_half' ELSE 'bw_whole' END)
      OR (v_payload->>'pricing_mode' NOT LIKE 'base_fallback_%' AND
        (v_payload->>'commercial_coverage_pct')::numeric <> (v_payload->>'base_content_coverage_pct')::numeric)
      OR (v_payload->>'native_text_line_count'='0' AND v_payload->>'eligible_vector_content'='false'
        AND (v_payload->>'base_content_coverage_pct')::numeric<>0)
      OR (v_payload->>'is_blank'='true' AND (
        (v_payload->>'base_content_coverage_pct')::numeric<>0 OR (v_payload->>'visual_content_union_pct')::numeric<>0
        OR (v_payload->>'logo_coverage_pct')::numeric<>0 OR v_payload->>'logo_state'<>'NOT_DETECTED'
        OR v_payload->>'visual_only'<>'false' OR v_payload->>'native_text_line_count'<>'0'
        OR v_payload->>'eligible_vector_content'<>'false' OR v_payload->>'ordinary_image_present'<>'false'))
      END) THEN RETURN; END IF;
        END IF;
        IF v_payload->>'is_blank'='true' THEN
          IF v_page->>'tier_code' IS DISTINCT FROM 'bw_blank' OR v_black_value<>0 THEN RETURN; END IF;
          v_file_blank:=v_file_blank+1;
        ELSE
          IF v_page->>'tier_code' IS NULL OR v_page->>'tier_code' NOT IN ('bw_minimum','bw_quarter','bw_half','bw_whole') THEN RETURN; END IF;
          v_file_printable:=v_file_printable+1; v_file_black:=v_file_black+v_black_value;
        END IF;
        v_file_actual:=v_file_actual+1;
      END LOOP;
      IF v_file_actual<>v_file_source THEN RETURN; END IF;
      v_seen:=v_seen+v_file_actual; v_printable:=v_printable+v_file_printable;
      v_blank:=v_blank+v_file_blank; v_black:=v_black+v_file_black;
    END LOOP;
    IF v_seen<>v_source THEN RETURN; END IF;
    RETURN QUERY SELECT v_source,v_printable,v_blank,v_black;
    RETURN;
  END IF;

  IF pg_catalog.jsonb_typeof(p_snapshot) IS DISTINCT FROM 'object'
     OR p_snapshot->>'version' IS DISTINCT FROM '4'
     OR p_snapshot->>'service_code' IS DISTINCT FROM 'bw_print'
     OR p_snapshot->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v8'
     OR pg_catalog.jsonb_typeof(p_snapshot->'total_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'copies') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'files') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_items') IS DISTINCT FROM 'array' THEN
    RETURN;
  END IF;

  v_source := (p_snapshot->>'total_pages_per_copy')::integer;
  IF v_source <= 0 OR (p_snapshot->>'copies')::integer <= 0
     OR pg_catalog.jsonb_array_length(p_snapshot->'files') <= 0 THEN
    RETURN;
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    pg_catalog.count(*) FILTER (
      WHERE page.value->'analysis_payload'->>'is_blank' = 'false'
    )::integer,
    pg_catalog.count(*) FILTER (
      WHERE page.value->'analysis_payload'->>'is_blank' = 'true'
    )::integer,
    COALESCE(pg_catalog.sum(
      CASE WHEN page.value->'analysis_payload'->>'is_blank' = 'false'
        THEN (page.value->>'black_coverage_pct')::numeric ELSE 0 END
    ), 0),
    pg_catalog.count(*) FILTER (
      WHERE pg_catalog.jsonb_typeof(page.value) IS DISTINCT FROM 'object'
         OR pg_catalog.jsonb_typeof(page.value->'page_number') IS DISTINCT FROM 'number'
         OR (page.value->>'page_number')::integer <= 0
         OR page.value->>'file_id' IS NULL
         OR pg_catalog.jsonb_typeof(page.value->'black_coverage_pct') IS DISTINCT FROM 'number'
         OR (page.value->>'black_coverage_pct')::numeric NOT BETWEEN 0 AND 100
         OR pg_catalog.jsonb_typeof(page.value->'analysis_payload') IS DISTINCT FROM 'object'
         OR page.value->'analysis_payload'->>'algorithm_version'
              IS DISTINCT FROM 'bw-printable-visual-v8'
         OR pg_catalog.jsonb_typeof(page.value->'analysis_payload'->'is_blank')
              IS DISTINCT FROM 'boolean'
         OR (
           page.value->'analysis_payload'->>'is_blank' = 'true'
           AND (
             page.value->>'tier_code' IS DISTINCT FROM 'bw_blank'
             OR (page.value->>'black_coverage_pct')::numeric <> 0
           )
         )
         OR (
           page.value->'analysis_payload'->>'is_blank' = 'false'
           AND page.value->>'tier_code' = 'bw_blank'
         )
    )::integer
  INTO v_page_count, v_printable, v_blank, v_black, v_invalid
  FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS page(value);

  IF v_page_count <> v_source OR v_invalid <> 0
     OR v_printable + v_blank <> v_source THEN
    RETURN;
  END IF;

  RETURN QUERY SELECT v_source, v_printable, v_blank, v_black;
EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
  IF p_snapshot->>'version'='5' THEN RETURN; END IF;
  RAISE;
END;
$function$;

RESET ROLE;

SET LOCAL ROLE swiftpress_bw_cost_owner;

CREATE OR REPLACE FUNCTION public.calculate_bw_print_cost_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_file_count integer;
  v_active_file_count integer;
  v_total_pages integer;
  v_evidence_page_count integer;
  v_page_subtotal numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files_snapshot jsonb;
  v_page_work jsonb;
  v_pages_snapshot jsonb;
  v_finishing_snapshot jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_description text;
  v_visual_tier_code text;
  v_cost_evidence jsonb := '[]'::jsonb;
  v_algorithms jsonb;
  v_algorithm text;
  v_version integer;
BEGIN
  IF p_submission_id IS NULL
     OR (
       p_customer_id IS NOT NULL
       AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL)
     )
     OR (
       p_customer_id IS NULL
       AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL)
     ) THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND customer_id = p_customer_id
        AND guest_session_id IS NULL
        AND order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND customer_id IS NULL
        AND order_type = 'walk_in'
        AND guest_session_id = p_guest_session_id
        AND branch_id = p_guest_branch_id
        AND expires_at > pg_catalog.clock_timestamp()
      )
    )
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity <= 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' IN ('bw-printable-visual-v8','bw-printable-visual-v9')
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.sum(file_record.page_count) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' IN ('bw-printable-visual-v8','bw-printable-visual-v9')
    )::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' IN ('bw-printable-visual-v8','bw-printable-visual-v9')
    )
  INTO v_file_count, v_active_file_count, v_total_pages, v_files_snapshot
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'bw_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count IS NULL OR v_file_count = 0
     OR v_file_count <> v_active_file_count
     OR v_total_pages IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      page_record.black_coverage_pct IS NULL OR page_record.black_coverage_pct NOT BETWEEN 0 AND 100
      OR tier_record.service_code IS DISTINCT FROM 'bw_print'
      OR (analysis_record.summary->>'algorithm_version'='bw-printable-visual-v9' AND NOT tier_record.is_active)
      OR (page_record.analysis_payload->>'is_blank'='true' AND page_record.black_coverage_pct<>0)
      OR page_record.tier_code_snapshot IS DISTINCT FROM tier_record.tier_code
      OR page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM analysis_record.summary->>'algorithm_version'
      OR CASE WHEN analysis_record.summary->>'algorithm_version'='bw-printable-visual-v8' THEN (
      page_record.black_coverage_pct IS NULL
      OR page_record.analysis_payload->>'algorithm_version'
        IS DISTINCT FROM 'bw-printable-visual-v8'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')
        IS DISTINCT FROM 'boolean'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only')
        IS DISTINCT FROM 'boolean'
      OR page_record.analysis_payload->>'visual_content_state'
        NOT IN ('DETECTED', 'NOT_DETECTED')
      OR page_record.analysis_payload->>'logo_state'
        NOT IN ('DETECTED', 'NOT_DETECTED', 'UNCERTAIN')
      OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (
        page_record.analysis_payload->>'logo_state' = 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <= 0
      )
      OR (
        page_record.analysis_payload->>'logo_state' <> 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'true'
        AND (
          tier_record.tier_code <> 'bw_blank'
          OR tier_record.trigger_type <> 'blank_content'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
          OR page_record.analysis_payload->>'visual_only' <> 'false'
          OR page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          OR page_record.analysis_payload->>'logo_state' <> 'NOT_DETECTED'
        )
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'false'
        AND (
          tier_record.tier_code NOT IN ('bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole')
          OR tier_record.trigger_type <> 'percentage_range'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
            NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'true'
        AND (
          page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'false'
        AND CASE
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 8.57 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 13.29 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'QUARTER_VISUAL'
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 19.95 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'MEDIUM_VISUAL'
          ELSE
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'WHOLE_VISUAL'
        END
      )

      ) ELSE (CASE WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload) IS DISTINCT FROM 'object' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'native_text_line_count') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'base_content_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'base_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'eligible_vector_content') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_charge_applicable') IS DISTINCT FROM 'boolean' OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'ordinary_image_present') IS DISTINCT FROM 'boolean' THEN true ELSE
      (page_record.analysis_payload->>'base_content_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'base_content_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'base_content_coverage_pct')::numeric OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'commercial_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'commercial_coverage_pct')::numeric OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'visual_content_union_pct')::numeric,2) <> (page_record.analysis_payload->>'visual_content_union_pct')::numeric OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR pg_catalog.round((page_record.analysis_payload->>'logo_coverage_pct')::numeric,2) <> (page_record.analysis_payload->>'logo_coverage_pct')::numeric
      OR ((page_record.analysis_payload->>'visual_content_union_pct')::numeric>0 AND NOT (page_record.analysis_payload->>'ordinary_image_present')::boolean)
      OR (page_record.analysis_payload->>'native_text_line_count')::numeric < 0
      OR (page_record.analysis_payload->>'native_text_line_count')::numeric > 2147483647
      OR pg_catalog.trunc((page_record.analysis_payload->>'native_text_line_count')::numeric) <> (page_record.analysis_payload->>'native_text_line_count')::numeric
      OR page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v9'
      OR (page_record.analysis_payload ? 'commercial_tier_policy' AND page_record.analysis_payload->'commercial_tier_policy' IS DISTINCT FROM '"bw-v9-commercial-20-35-50-v1"'::jsonb)
      OR page_record.analysis_payload->>'logo_state' IS NULL OR page_record.analysis_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
      OR (page_record.analysis_payload->>'logo_state'='DETECTED') IS DISTINCT FROM ((page_record.analysis_payload->>'logo_coverage_pct')::numeric>0)
      OR page_record.analysis_payload->>'pricing_mode' IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'is_blank')::boolean THEN 'blank' WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58 THEN CASE WHEN (page_record.analysis_payload->>'eligible_vector_content')::boolean OR (page_record.analysis_payload->>'native_text_line_count')::numeric>=5 THEN 'base_and_visual' ELSE 'visual_only' END WHEN (page_record.analysis_payload->>'native_text_line_count')::numeric>0 OR (page_record.analysis_payload->>'eligible_vector_content')::boolean THEN 'base_only' WHEN (page_record.analysis_payload->>'ordinary_image_present')::boolean THEN 'base_fallback_subthreshold_image' WHEN page_record.analysis_payload->>'logo_state'='DETECTED' THEN 'base_fallback_logo_only' ELSE 'base_only' END)
      OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<8.58 THEN NULL WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<13.30 THEN 'QUARTER_VISUAL' WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<19.96 THEN 'MEDIUM_VISUAL' ELSE 'WHOLE_VISUAL' END)
      OR page_record.analysis_payload->>'visual_content_state' IS DISTINCT FROM CASE WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58 THEN 'DETECTED' ELSE 'NOT_DETECTED' END
      OR (page_record.analysis_payload->>'visual_charge_applicable')::boolean IS DISTINCT FROM ((page_record.analysis_payload->>'visual_content_union_pct')::numeric>=8.58)
      OR (page_record.analysis_payload->>'base_charge_applicable')::boolean IS DISTINCT FROM (page_record.analysis_payload->>'pricing_mode' NOT IN ('blank','visual_only'))
      OR (page_record.analysis_payload->>'logo_charge_applicable')::boolean IS DISTINCT FROM
        (NOT (page_record.analysis_payload->>'is_blank')::boolean AND NOT (page_record.analysis_payload->>'visual_only')::boolean AND page_record.analysis_payload->>'logo_state'='DETECTED')
      OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN (page_record.analysis_payload->>'is_blank')::boolean THEN 'bw_blank' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 20 ELSE 25 END) THEN 'bw_minimum' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 35 ELSE 50 END) THEN 'bw_quarter' WHEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<=(CASE WHEN page_record.analysis_payload->>'commercial_tier_policy'='bw-v9-commercial-20-35-50-v1' THEN 50 ELSE 75 END) THEN 'bw_half' ELSE 'bw_whole' END)
      OR (page_record.analysis_payload->>'pricing_mode' NOT LIKE 'base_fallback_%' AND
        (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> (page_record.analysis_payload->>'base_content_coverage_pct')::numeric)
      OR (page_record.analysis_payload->>'native_text_line_count'='0' AND page_record.analysis_payload->>'eligible_vector_content'='false'
        AND (page_record.analysis_payload->>'base_content_coverage_pct')::numeric<>0)
      OR (page_record.analysis_payload->>'is_blank'='true' AND (
        (page_record.analysis_payload->>'base_content_coverage_pct')::numeric<>0 OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric<>0
        OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric<>0 OR page_record.analysis_payload->>'logo_state'<>'NOT_DETECTED'
        OR page_record.analysis_payload->>'visual_only'<>'false' OR page_record.analysis_payload->>'native_text_line_count'<>'0'
        OR page_record.analysis_payload->>'eligible_vector_content'<>'false' OR page_record.analysis_payload->>'ordinary_image_present'<>'false'))
      END) END
    ), false),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'coverage_tier_id', page_record.coverage_tier_id,
        'tier_code_snapshot', page_record.tier_code_snapshot,
        'tier_name_snapshot', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number
      ) ORDER BY file_record.file_sequence, page_record.page_number
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number,
        'tier_code', page_record.tier_code_snapshot,
        'tier_name', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_evidence_page_count, v_invalid_evidence, v_page_work, v_pages_snapshot
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'bw_print'
   AND analysis_record.status = 'completed'
   AND analysis_record.summary->>'algorithm_version' IN ('bw-printable-visual-v8','bw-printable-visual-v9')
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
   AND file_record.order_id IS NULL
   AND file_record.deleted_at IS NULL
   AND file_record.validation_status = 'valid'
   AND file_record.sha256_hex IS NOT NULL
  JOIN public.coverage_tiers AS tier_record
    ON tier_record.id = page_record.coverage_tier_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_evidence_page_count IS DISTINCT FROM v_total_pages OR v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 pricing evidence is incomplete or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
    LEFT JOIN public.file_page_analyses p ON p.file_analysis_id=a.id
    WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
    GROUP BY f.id,f.page_count HAVING pg_catalog.count(p.id)<>f.page_count
      OR pg_catalog.count(DISTINCT p.page_number)<>f.page_count
      OR pg_catalog.min(p.page_number)<>1 OR pg_catalog.max(p.page_number)<>f.page_count
  ) THEN RAISE EXCEPTION 'SwiftPress B&W source page identity is inconsistent' USING ERRCODE='55000'; END IF;
  SELECT pg_catalog.jsonb_agg(version ORDER BY version) INTO v_algorithms FROM (
    SELECT DISTINCT a.summary->>'algorithm_version' AS version
    FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
    WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
  ) versions;
  v_version := CASE WHEN v_algorithms='["bw-printable-visual-v8"]'::jsonb THEN 4 ELSE 5 END;
  v_algorithm := CASE WHEN pg_catalog.jsonb_array_length(v_algorithms)=1 THEN v_algorithms->>0 ELSE 'bw-printable-visual-mixed-v8-v9' END;
  IF v_version=5 THEN
    SELECT pg_catalog.jsonb_agg(file.value || pg_catalog.jsonb_build_object('algorithm_version',a.summary->>'algorithm_version') ORDER BY (file.value->>'file_sequence')::integer)
    INTO v_files_snapshot FROM pg_catalog.jsonb_array_elements(v_files_snapshot) file(value)
    JOIN public.file_analyses a ON a.id=(file.value->>'analysis_id')::uuid;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      coverage_tier_id uuid,
      tier_code_snapshot text,
      tier_name_snapshot text,
      black_coverage_pct numeric,
      analysis_payload jsonb,
      original_file_name text,
      file_sequence integer,
      page_number integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'algorithm_version'='bw-printable-visual-v8'
       OR v_page.analysis_payload->>'pricing_mode'<>'visual_only' THEN
    IF v_page.analysis_payload->>'is_blank' = 'true' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code = 'bw_blank'
        AND tier_record.trigger_type = 'blank_content';

      IF NOT FOUND OR v_rate.amount <> 0 THEN
        RAISE EXCEPTION 'SwiftPress B&W Blank rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - Blank', v_page.original_file_name, v_page.page_number
      );
    ELSE
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code IN ('bw_minimum','bw_quarter','bw_half','bw_whole');

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W base price rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name, v_page.page_number, v_page.tier_name_snapshot
      );
    END IF;

    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
      v_description, v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.tier_code_snapshot,
        'coverage_pct', (v_page.analysis_payload->>'commercial_coverage_pct')::numeric,
        'coverage_basis', CASE
          WHEN v_page.analysis_payload->>'is_blank' = 'true' THEN 'blank'
          WHEN v_page.analysis_payload->>'visual_only' = 'true' THEN 'visual_only'
          WHEN v_page.analysis_payload->>'algorithm_version'='bw-printable-visual-v9' THEN 'native_text_paragraph_spacing_and_vectors'
          ELSE 'text'
        END,
        'file_sequence', v_page.file_sequence,
        'page_number', v_page.page_number
      )
    );
    v_cost_evidence := v_cost_evidence || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('component','base','file_page_analysis_id',v_page.id,'document_print_rate_id',v_rate.id,'finishing_rate_id',NULL,'quantity',v_submission.quantity,'unit_amount',v_rate.amount,'line_amount',pg_catalog.round(v_submission.quantity*v_rate.amount,2),'is_provisional_snapshot',v_rate.is_provisional));
    v_provisional := v_provisional OR v_rate.is_provisional;

    END IF;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND (v_page.analysis_payload->>'algorithm_version'='bw-printable-visual-v9' OR v_page.analysis_payload->>'visual_only'='false')
       AND v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code := CASE v_page.analysis_payload->>'visual_surcharge_tier'
        WHEN 'QUARTER_VISUAL' THEN 'bw_visual_quarter'
        WHEN 'MEDIUM_VISUAL' THEN 'bw_visual_medium'
        WHEN 'WHOLE_VISUAL' THEN 'bw_visual_whole'
        ELSE NULL
      END;

      IF v_visual_tier_code IS NULL THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge classification is invalid'
          USING ERRCODE = '55000';
      END IF;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = v_visual_tier_code
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          CASE WHEN v_page.analysis_payload->>'algorithm_version'='bw-printable-visual-v9'
                    AND v_page.analysis_payload->>'pricing_mode'='visual_only'
            THEN '%s - Page %s - %s - Visual Coverage Pricing'
            ELSE '%s - Page %s - %s surcharge'
          END,
          v_page.original_file_name,
          v_page.page_number,
          CASE v_visual_tier_code
            WHEN 'bw_visual_quarter' THEN 'Quarter visual'
            WHEN 'bw_visual_medium' THEN 'Medium visual'
            ELSE 'Whole visual'
          END
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'visual_content',
          'visual_tier', v_page.analysis_payload->>'visual_surcharge_tier',
          'coverage_pct', (v_page.analysis_payload->>'visual_content_union_pct')::numeric
        )
      );
      v_cost_evidence := v_cost_evidence || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('component','visual_content','file_page_analysis_id',v_page.id,'document_print_rate_id',v_rate.id,'finishing_rate_id',NULL,'quantity',v_submission.quantity,'unit_amount',v_rate.amount,'line_amount',pg_catalog.round(v_submission.quantity*v_rate.amount,2),'is_provisional_snapshot',v_rate.is_provisional));
    v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = 'bw_logo'
        AND tier_record.is_active;

      IF NOT FOUND OR v_rate.amount <> 2.00 THEN
        RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          '%s - Page %s - Logo', v_page.original_file_name, v_page.page_number
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'logo',
          'coverage_pct', (v_page.analysis_payload->>'logo_coverage_pct')::numeric
        )
      );
      v_cost_evidence := v_cost_evidence || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('component','logo','file_page_analysis_id',v_page.id,'document_print_rate_id',v_rate.id,'finishing_rate_id',NULL,'quantity',v_submission.quantity,'unit_amount',v_rate.amount,'line_amount',pg_catalog.round(v_submission.quantity*v_rate.amount,2),'is_provisional_snapshot',v_rate.is_provisional));
    v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id = p_submission_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code = finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable'
      USING ERRCODE = '55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*, rate_record.id AS rate_id,
      rate_record.amount, rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_record.finishing_code
     AND rate_record.is_active
    WHERE finishing_record.submission_id = p_submission_id
    ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'bw_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        WHEN 'folder_long' THEN 'Folder - Long'
        WHEN 'folder_short' THEN 'Folder - Short'
        WHEN 'expanding_envelope_long' THEN 'Expanding Envelope - Long'
        WHEN 'expanding_envelope_short' THEN 'Expanding Envelope - Short'
        WHEN 'brown_envelope_long' THEN 'Brown Envelope - Long'
        WHEN 'brown_envelope_short' THEN 'Brown Envelope - Short'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'finishing_code',v_rate.finishing_code, 'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_cost_evidence := v_cost_evidence || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('component','finishing','finishing_code',v_rate.finishing_code,'target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number,'document_print_rate_id',NULL,'finishing_rate_id',v_rate.rate_id,'quantity',v_rate.quantity,'unit_amount',v_rate.amount,'line_amount',pg_catalog.round(v_rate.quantity*v_rate.amount,2),'is_provisional_snapshot',v_rate.is_provisional));
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'), 0),
    COALESCE(pg_catalog.sum(line_amount) FILTER (
      WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
    ), 0)
  INTO v_page_subtotal, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
    ),
    '[]'::jsonb
  )
  INTO v_finishing_snapshot
  FROM public.submission_finishing_items AS finishing_record
  WHERE finishing_record.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_total_pages,
      subtotal_amount = v_page_subtotal,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_subtotal + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version',v_version,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'bw_print',
        'algorithm_version', v_algorithm,
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'copies', v_submission.quantity,
        'total_pages_per_copy', v_total_pages,
        'files', v_files_snapshot,
        'page_analyses', v_pages_snapshot,
        'finishing_items', v_finishing_snapshot,
        'subtotal_amount', v_page_subtotal,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_subtotal + v_finishing_total
      )
  WHERE id = p_submission_id;

  IF v_version=5 THEN
    UPDATE public.order_submissions SET calculation_snapshot=calculation_snapshot || pg_catalog.jsonb_build_object(
      'algorithm_versions',v_algorithms,
      'cost_items',v_cost_evidence)
    WHERE id=p_submission_id;
  END IF;

  RETURN public.get_bw_print_cost_preview_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);
END;
$function$;

RESET ROLE;

SET LOCAL ROLE swiftpress_colored_cost_owner;

CREATE OR REPLACE FUNCTION public.get_colored_print_cost_preview_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'service', pg_catalog.jsonb_build_object(
      'code', service_record.code,
      'display_name', service_record.display_name
    ),
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'paper_stock_display_name', submission_record.calculation_snapshot->>'paper_stock_display_name',
    'quantity', submission_record.quantity,
    'total_pages', submission_record.total_pages,
    'printable_pages', (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer,
    'blank_pages', (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration,
    'calculation_snapshot', submission_record.calculation_snapshot,
    'page_cost_contract',pg_catalog.jsonb_build_object(
      'version',1,
      'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'file_page_analysis_id',p.id,'file_id',f.id,'page_number',p.page_number,
        'is_blank',CASE WHEN 'colored_print'='bw_print' THEN p.analysis_payload->'is_blank'
          ELSE pg_catalog.to_jsonb(p.analysis_payload->>'page_classification'='BLANK') END
      ) ORDER BY f.file_sequence,p.page_number)
      FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
      JOIN public.file_page_analyses p ON p.file_analysis_id=a.id
      WHERE f.submission_id=submission_record.id AND f.deleted_at IS NULL
        AND a.service_code='colored_print' AND a.status='completed'),'[]'::jsonb),
      'items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'cost_item_id',c.id,'file_page_analysis_id',c.file_page_analysis_id,
        'target_file_id',c.metadata->'target_file_id','target_page_number',c.metadata->'target_page_number'
      ) ORDER BY c.id) FROM public.submission_cost_items c
      WHERE c.submission_id=submission_record.id),'[]'::jsonb)
    ),
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'mime_type', file_record.mime_type,
          'page_count', file_record.page_count,
          'has_preview', file_record.preview_object_path IS NOT NULL
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
      )
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', cost_record.id,
          'item_type', cost_record.item_type,
          'description', cost_record.description,
          'quantity', cost_record.quantity,
          'unit_amount', cost_record.unit_amount,
          'line_amount', cost_record.line_amount,
          'is_provisional_snapshot', cost_record.is_provisional_snapshot,
          'metadata', cost_record.metadata
        ) ORDER BY cost_record.id
      )
      FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'finishing_amount', submission_record.finishing_amount,
    'total_amount', submission_record.total_amount
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.customer_id IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.total_pages IS NOT NULL
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot) = 'object'
    AND submission_record.calculation_snapshot->>'version' = '5'
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
    AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
    AND submission_record.calculation_snapshot->>'branch_id' = submission_record.branch_id::text
    AND submission_record.calculation_snapshot->>'paper_size' = submission_record.paper_size::text
    AND submission_record.calculation_snapshot->>'paper_stock'
      IS NOT DISTINCT FROM submission_record.colored_paper_stock::text
    AND submission_record.calculation_snapshot->>'copies' = submission_record.quantity::text
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'source_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'printable_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'blank_pages_skipped_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'monochrome_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'actual_color_pages_per_copy') = 'number'
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer
    AND submission_record.total_pages
      = (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

RESET ROLE;

SET LOCAL ROLE swiftpress_colored_cost_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_colored_print_cost_preview_engine(p_customer_id uuid, p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF p_customer_id IS NULL OR p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'service', pg_catalog.jsonb_build_object(
      'code', service_record.code,
      'display_name', service_record.display_name
    ),
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'paper_stock_display_name', submission_record.calculation_snapshot->>'paper_stock_display_name',
    'quantity', submission_record.quantity,
    'total_pages', submission_record.total_pages,
    'printable_pages', (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer,
    'blank_pages', (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration,
    'calculation_snapshot', submission_record.calculation_snapshot,
    'page_cost_contract',pg_catalog.jsonb_build_object(
      'version',1,
      'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'file_page_analysis_id',p.id,'file_id',f.id,'page_number',p.page_number,
        'is_blank',CASE WHEN 'colored_print'='bw_print' THEN p.analysis_payload->'is_blank'
          ELSE pg_catalog.to_jsonb(p.analysis_payload->>'page_classification'='BLANK') END
      ) ORDER BY f.file_sequence,p.page_number)
      FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
      JOIN public.file_page_analyses p ON p.file_analysis_id=a.id
      WHERE f.submission_id=submission_record.id AND f.deleted_at IS NULL
        AND a.service_code='colored_print' AND a.status='completed'),'[]'::jsonb),
      'items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'cost_item_id',c.id,'file_page_analysis_id',c.file_page_analysis_id,
        'target_file_id',c.metadata->'target_file_id','target_page_number',c.metadata->'target_page_number'
      ) ORDER BY c.id) FROM public.submission_cost_items c
      WHERE c.submission_id=submission_record.id),'[]'::jsonb)
    ),
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'mime_type', file_record.mime_type,
          'page_count', file_record.page_count,
          'has_preview', file_record.preview_object_path IS NOT NULL
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
      )
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', cost_record.id,
          'item_type', cost_record.item_type,
          'description', cost_record.description,
          'quantity', cost_record.quantity,
          'unit_amount', cost_record.unit_amount,
          'line_amount', cost_record.line_amount,
          'is_provisional_snapshot', cost_record.is_provisional_snapshot,
          'metadata', cost_record.metadata
        ) ORDER BY cost_record.id
      )
      FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'finishing_amount', submission_record.finishing_amount,
    'total_amount', submission_record.total_amount
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = p_customer_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type = 'registered'
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.total_pages IS NOT NULL
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot) = 'object'
    AND submission_record.calculation_snapshot->>'version' = '5'
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
    AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
    AND submission_record.calculation_snapshot->>'branch_id' = submission_record.branch_id::text
    AND submission_record.calculation_snapshot->>'paper_size' = submission_record.paper_size::text
    AND submission_record.calculation_snapshot->>'paper_stock'
      IS NOT DISTINCT FROM submission_record.colored_paper_stock::text
    AND submission_record.calculation_snapshot->>'copies' = submission_record.quantity::text
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'source_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'printable_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'blank_pages_skipped_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'monochrome_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'actual_color_pages_per_copy') = 'number'
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer
    AND submission_record.total_pages
      = (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

RESET ROLE;

SET LOCAL ROLE swiftpress_bw_cost_owner;

CREATE OR REPLACE FUNCTION public.get_bw_print_cost_preview_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF p_submission_id IS NULL
     OR (
       p_customer_id IS NOT NULL
       AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL)
     )
     OR (
       p_customer_id IS NULL
       AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL)
     ) THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id',submission_record.id,'status',submission_record.status,
    'is_locked',submission_record.configuration_locked_at IS NOT NULL,
    'branch',pg_catalog.jsonb_build_object('id',branch_record.id,'name',branch_record.name,'address',branch_record.address),
    'service',pg_catalog.jsonb_build_object('code',service_record.code,'display_name',service_record.display_name),
    'paper_size',submission_record.paper_size,'quantity',submission_record.quantity,
    'total_pages',submission_record.total_pages,'uses_provisional_configuration',submission_record.uses_provisional_configuration,
    'calculation_snapshot',submission_record.calculation_snapshot,
    'page_cost_contract',pg_catalog.jsonb_build_object(
      'version',1,
      'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'file_page_analysis_id',p.id,'file_id',f.id,'page_number',p.page_number,
        'is_blank',CASE WHEN 'bw_print'='bw_print' THEN p.analysis_payload->'is_blank'
          ELSE pg_catalog.to_jsonb(p.analysis_payload->>'page_classification'='BLANK') END
      ) ORDER BY f.file_sequence,p.page_number)
      FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
      JOIN public.file_page_analyses p ON p.file_analysis_id=a.id
      WHERE f.submission_id=submission_record.id AND f.deleted_at IS NULL
        AND a.service_code='bw_print' AND a.status='completed'),'[]'::jsonb),
      'items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'cost_item_id',c.id,'file_page_analysis_id',c.file_page_analysis_id,
        'target_file_id',c.metadata->'target_file_id','target_page_number',c.metadata->'target_page_number'
      ) ORDER BY c.id) FROM public.submission_cost_items c
      WHERE c.submission_id=submission_record.id),'[]'::jsonb)
    ),
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,
      'mime_type',file_record.mime_type,'page_count',file_record.page_count,'has_preview',file_record.preview_object_path IS NOT NULL
    ) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record
      WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb),
    'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id)
      FROM public.submission_finishing_items AS finishing_record WHERE finishing_record.submission_id=submission_record.id),'[]'::jsonb),
    'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',cost_record.id,'item_type',cost_record.item_type,'description',cost_record.description,
      'quantity',cost_record.quantity,'unit_amount',cost_record.unit_amount,'line_amount',cost_record.line_amount,
      'is_provisional_snapshot',cost_record.is_provisional_snapshot,'metadata',cost_record.metadata
    ) ORDER BY cost_record.id) FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id=submission_record.id),'[]'::jsonb),
    'subtotal_amount',submission_record.subtotal_amount,'finishing_amount',submission_record.finishing_amount,
    'total_amount',submission_record.total_amount
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record ON branch_record.id=submission_record.branch_id
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE submission_record.id=p_submission_id AND submission_record.service_code='bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND submission_record.customer_id = p_customer_id
        AND submission_record.guest_session_id IS NULL
        AND submission_record.order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND submission_record.customer_id IS NULL
        AND submission_record.order_type = 'walk_in'
        AND submission_record.guest_session_id = p_guest_session_id
        AND submission_record.branch_id = p_guest_branch_id
        AND submission_record.expires_at > pg_catalog.clock_timestamp()
      )
    )
    AND submission_record.status IN ('draft','payment_pending')
    AND submission_record.total_pages IS NOT NULL AND submission_record.total_amount>0
    AND submission_record.calculation_snapshot<>'{}'::jsonb;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W preview is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

DO $metadata$ BEGIN
  IF EXISTS (SELECT 1 FROM mr01_correction_metadata b LEFT JOIN pg_catalog.pg_proc p ON p.oid=b.oid
    WHERE p.oid IS NULL OR ROW(p.proowner,p.proacl,p.prosecdef,p.provolatile,p.proconfig,p.proargtypes,p.prorettype)
      IS DISTINCT FROM ROW(b.proowner,b.proacl,b.prosecdef,b.provolatile,b.proconfig,b.proargtypes,b.prorettype))
  THEN RAISE EXCEPTION 'MR-01 correction changed protected metadata' USING ERRCODE='55000'; END IF;
END $metadata$;
COMMIT;
