-- V8 additive accepting contract. Historical V4--V7 functions/evidence remain valid.
-- Advertised policy remains V7 until the separately ordered activation migration.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE v8_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE v8_schema_before ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE v8_functions_before ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid IN('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure,'public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure,'public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure,'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,'public.enforce_colored_printable_output()'::regprocedure,'public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure,'public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.get_guest_colored_print_analysis_results(uuid,text,uuid)'::regprocedure,'public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure,'public.requeue_registered_customer_stale_colored_analyses(uuid)'::regprocedure,'public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure,'public.swiftpress_colored_snapshot_production_counts(jsonb)'::regprocedure);
GRANT swiftpress_colored_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_colored_cost_owner;
CREATE FUNCTION public.swiftpress_colored_v8_evidence_valid(p jsonb,p_coverage numeric,p_tier text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF p->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'
 OR p->>'commercial_tier_policy' IS DISTINCT FROM 'colored-v8-mr02-neutral-black-text-v1'
 OR p->'evidence'->>'commercial_pixel_policy' IS DISTINCT FROM 'native-neutral-black-exclusion-source-rgb-v1'
 OR jsonb_typeof(p->'evidence'->'commercial_content_pixel_count') IS DISTINCT FROM 'number'
 OR p->'evidence'->'commercial_content_pixel_count' IS DISTINCT FROM p->'evidence'->'pricing_qualifying_pixel_count' THEN RETURN false; END IF;
 -- Reuse only the frozen structural/mathematical proof, not its version identity.
 RETURN public.swiftpress_colored_v7_evidence_valid(p||jsonb_build_object(
  'algorithm_version','colored-printable-color-v7','commercial_tier_policy','colored-v7-mr02-visual-only-bw-text-v1'),p_coverage,p_tier);
EXCEPTION WHEN data_exception THEN RETURN false;
END $f$;
CREATE FUNCTION public.swiftpress_colored_commercial_evidence_valid(p jsonb,p_coverage numeric,p_tier text)
RETURNS boolean LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT CASE p->>'algorithm_version'
  WHEN 'colored-printable-color-v7' THEN public.swiftpress_colored_v7_evidence_valid(p,p_coverage,p_tier)
  WHEN 'colored-printable-color-v8' THEN public.swiftpress_colored_v8_evidence_valid(p,p_coverage,p_tier)
  ELSE false END
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text),public.swiftpress_colored_commercial_evidence_valid(jsonb,numeric,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text),public.swiftpress_colored_commercial_evidence_valid(jsonb,numeric,text) TO swiftpress_file_analysis_owner,swiftpress_registered_order_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'e7ca6402996e605094549acc5c95870a' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: calculate_colored_print_cost_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.calculate_colored_print_cost_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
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
  v_base_tier text;
  v_visual_tier text;
  v_tier_label text;
  v_file_count integer;
  v_active_file_count integer;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_page_total numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files jsonb;
  v_page_work jsonb;
  v_pages jsonb;
  v_finishing jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_stock_name text;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock_shared(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.paper_size IS NULL
     OR v_submission.quantity <= 0
     OR (
       v_submission.colored_paper_stock IS NULL
       AND v_submission.paper_size NOT IN ('short', 'a4', 'long')
     )
     OR (
       v_submission.colored_paper_stock IS NOT NULL
       AND v_submission.paper_size NOT IN ('a4', 'a5')
     ) THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  v_stock_name := CASE v_submission.colored_paper_stock
    WHEN 'c2s_glossy_120' THEN 'C2S Glossy — 120 gsm'
    WHEN 'c2s_glossy_150' THEN 'C2S Glossy — 150 gsm'
    WHEN 'c2s_matte_150' THEN 'C2S Matte — 150 gsm'
    ELSE 'Standard Bond'
  END;

  SELECT
    counts.source_pages,
    counts.printable_pages,
    counts.blank_pages,
    counts.monochrome_pages,
    counts.actual_color_pages
  INTO v_source, v_printable, v_blank, v_mono, v_color
  FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;

  IF v_source IS NULL OR v_printable IS NULL OR v_printable = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'canonical_sha256_hex', file_record.canonical_sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )
  INTO v_file_count, v_active_file_count, v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_file_count <> v_active_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    COALESCE(
      pg_catalog.bool_or(
        CASE WHEN page_record.analysis_payload->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') THEN
          page_record.coverage_tier_id IS NULL OR page_record.colored_coverage_pct IS DISTINCT FROM (page_record.analysis_payload->>'colored_coverage_pct')::numeric OR NOT EXISTS(SELECT 1 FROM public.coverage_tiers t WHERE t.id=page_record.coverage_tier_id AND t.tier_code=page_record.tier_code_snapshot AND t.service_code='colored_print' AND t.is_active) OR NOT public.swiftpress_colored_commercial_evidence_valid(page_record.analysis_payload,page_record.colored_pricing_coverage_pct,page_record.tier_code_snapshot)
        ELSE (
        (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
          page_record.analysis_payload->>'page_classification'
          WHEN 'BLANK' THEN 'blank'
          WHEN 'MONOCHROME' THEN 'bw'
          ELSE 'colored'
        END
        OR page_record.coverage_tier_id IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(
          page_record.analysis_payload->'commercial_coverage_pct'
        ) IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(
            page_record.analysis_payload->'colored_pricing_coverage_pct'
          ) IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR (
          page_record.analysis_payload->>'color_detection_state' = 'UNCERTAIN'
          AND page_record.analysis_payload->>'page_classification' <> 'ACTUAL_COLOR'
        )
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
            OR (page_record.analysis_payload->>'algorithm_version'='colored-printable-color-v5' AND page_record.colored_pricing_coverage_pct <> 0)
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only'
              IS DISTINCT FROM 'false'
          )
        )
      ) END
      ),
      false
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'page_number', page_record.page_number,
        'analysis_payload', page_record.analysis_payload,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence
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
        'colored_coverage_pct', page_record.colored_coverage_pct,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_invalid_evidence, v_page_work, v_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'colored_print'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=page_record.coverage_tier_id
    WHERE file_record.submission_id=p_submission_id
      AND (page_record.analysis_payload->>'algorithm_version'='colored-printable-color-v6' AND (page_record.analysis_payload->>'is_blank' IS DISTINCT FROM CASE WHEN page_record.analysis_payload->>'page_classification'='BLANK' THEN 'true' ELSE 'false' END OR CASE WHEN COALESCE((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'exact_white_pixel_count') ~ '^[0-9]{1,15}$',false) THEN ((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric <> (page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric+(page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric OR (page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric <> (page_record.analysis_payload->'evidence'->>'exact_white_pixel_count')::numeric+(page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric OR (page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric > (page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric OR ((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric=0 AND page_record.analysis_payload->>'page_classification'<>'BLANK') OR ((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric>0 AND pg_catalog.round((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric*100/(page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric,2) IS DISTINCT FROM page_record.colored_pricing_coverage_pct) OR (page_record.analysis_payload->>'page_classification'='BLANK' AND ((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric<>0 OR page_record.colored_pricing_coverage_pct<>0)) OR (page_record.analysis_payload->>'page_classification'='MONOCHROME' AND ((page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric<>0 OR (page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric=0 OR page_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED')) OR (page_record.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric=0 AND page_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'UNCERTAIN') OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN page_record.analysis_payload->>'page_classification'='BLANK' THEN 'colored_blank' WHEN page_record.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN page_record.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN page_record.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END) OR page_record.analysis_payload->>'colored_tier_code' IS DISTINCT FROM tier_record.tier_code) ELSE true END))
  ) THEN RAISE EXCEPTION 'SwiftPress Colored V6 persisted coverage evidence is invalid' USING ERRCODE='55000'; END IF;

  IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8'))
    AND (SELECT count(DISTINCT p.value->'analysis_payload'->>'algorithm_version') FROM pg_catalog.jsonb_array_elements(v_pages) p)>1 THEN
    RAISE EXCEPTION 'Mixed historical and MR-02 analyses require a consistent policy' USING ERRCODE='55000';
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      page_number integer,
      analysis_payload jsonb,
      colored_pricing_coverage_pct numeric,
      original_file_name text,
      file_sequence integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') THEN
      v_base_tier:=CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text'
        THEN v_page.analysis_payload->>'bw_text_tier_code' ELSE v_page.analysis_payload->>'colored_tier_code' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
      WHERE r.is_active AND t.is_active AND t.tier_code=v_base_tier
      AND r.service_code=CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN 'bw_print' ELSE 'colored_print' END
      AND r.paper_size IS NOT DISTINCT FROM CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN NULL::public.paper_size ELSE v_submission.paper_size END;
      IF NOT FOUND OR (v_base_tier='colored_blank' AND v_rate.amount<>0) THEN RAISE EXCEPTION 'MR-02 page rate unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,
        CASE WHEN v_base_tier='colored_blank' THEN 'Blank' WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN 'Black text — B&W Base Pricing' ELSE CASE WHEN v_page.analysis_payload->>'algorithm_version'='colored-printable-color-v8' THEN 'Colored content pricing' ELSE 'Colored visual pricing' END END),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification',v_page.analysis_payload->>'page_classification',
        'pricing_family',v_page.analysis_payload->>'commercial_pricing_family','commercial_pricing_mode',v_page.analysis_payload->>'commercial_pricing_mode',
        'commercial_tier_policy',v_page.analysis_payload->>'commercial_tier_policy','tier_code',v_base_tier,'bw_surcharges_applied',false,'production_skipped',v_base_tier='colored_blank'));
      v_provisional:=v_provisional OR v_rate.is_provisional;
      CONTINUE;
    END IF;

    IF v_page.analysis_payload->>'page_classification' = 'BLANK' THEN
      v_base_tier := 'colored_blank';
      v_tier_label := 'Blank';
    ELSIF v_page.analysis_payload->>'page_classification' = 'MONOCHROME' THEN
      v_base_tier := CASE
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 25
          THEN 'bw_minimum'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 50
          THEN 'bw_quarter'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 75
          THEN 'bw_half'
        ELSE 'bw_whole'
      END;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND tier_record.tier_code = v_base_tier
        AND rate_record.is_active
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable'
          USING ERRCODE = '55000';
      END IF;

      IF v_page.analysis_payload->>'visual_only' <> 'true' THEN
        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - Monochrome — B&W Pricing',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'base',
            'classification', 'MONOCHROME',
            'pricing_family', 'bw',
            'bw_tier_code', v_base_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'visual_content_state' = 'DETECTED' THEN
        v_visual_tier := CASE
          WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50
            THEN 'bw_visual_high'
          ELSE 'bw_visual_low'
        END;

        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = v_visual_tier
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W visual surcharge',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'visual_content',
            'classification', 'MONOCHROME',
            'bw_tier_code', v_visual_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'logo_state' = 'DETECTED' THEN
        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = 'bw_logo'
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W logo',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'logo',
            'classification', 'MONOCHROME'
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      CONTINUE;
    ELSE
      v_base_tier := CASE
        WHEN v_page.colored_pricing_coverage_pct <= 17.29 THEN 'colored_minimum'
        WHEN v_page.colored_pricing_coverage_pct <= 26.73 THEN 'colored_quarter'
        WHEN v_page.colored_pricing_coverage_pct <= 40.97 THEN 'colored_medium'
        ELSE 'colored_whole'
      END;
      v_tier_label := CASE v_base_tier
        WHEN 'colored_minimum' THEN 'Minimum Color'
        WHEN 'colored_quarter' THEN 'Quarter Color'
        WHEN 'colored_medium' THEN 'Medium Color'
        ELSE 'Whole Color'
      END;
    END IF;

    SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
    INTO v_rate
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE rate_record.service_code = 'colored_print'
      AND rate_record.paper_size=v_submission.paper_size
      AND tier_record.tier_code = v_base_tier
      AND rate_record.is_active
      AND tier_record.is_active;

    IF NOT FOUND OR (v_base_tier = 'colored_blank' AND v_rate.amount<>0) THEN
      RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable'
        USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'colored_print', v_page.id,
      v_rate.id,
      pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,
        v_page.page_number,
        v_tier_label
      ),
      v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.analysis_payload->>'page_classification',
        'pricing_family', CASE
          WHEN v_base_tier = 'colored_blank' THEN 'blank'
          ELSE 'colored'
        END,
        'colored_tier_code', v_base_tier,
        'colored_pricing_coverage_pct', v_page.colored_pricing_coverage_pct,
        'bw_surcharges_applied', false,
        'production_skipped', v_base_tier = 'colored_blank'
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  FOR v_rate IN
    SELECT
      finishing_item.*,
      rate_record.id AS rate_id,
      rate_record.amount,
      rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_item
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_item.finishing_code
     AND rate_record.is_active
    WHERE finishing_item.submission_id = p_submission_id
    ORDER BY finishing_item.id
  LOOP
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'colored_print',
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
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'),
      0
    ),
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (
        WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
      ),
      0
    )
  INTO v_page_total, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_item) ORDER BY finishing_item.id),
    '[]'::jsonb
  )
  INTO v_finishing
  FROM public.submission_finishing_items AS finishing_item
  WHERE finishing_item.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_source,
      subtotal_amount = v_page_total,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_total + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version', CASE WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v8') THEN 8 WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8')) THEN 7 WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) AS page_record(value) WHERE page_record.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v6') THEN 6 ELSE 5 END,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', CASE WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v8') THEN 'colored-printable-color-v8' WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8')) THEN 'colored-printable-color-v7' WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) AS page_record(value) WHERE page_record.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v6') THEN 'colored-printable-color-v6' ELSE 'colored-printable-color-v5' END,
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'paper_stock', v_submission.colored_paper_stock,
        'paper_stock_display_name', v_stock_name,
        'copies', v_submission.quantity,
        'source_pages_per_copy', v_source,
        'printable_pages_per_copy', v_printable,
        'blank_pages_skipped_per_copy', v_blank,
        'monochrome_pages_per_copy', v_mono,
        'actual_color_pages_per_copy', v_color,
        'files', v_files,
        'page_analyses', v_pages,
        'finishing_items', v_finishing,
        'subtotal_amount', v_page_total,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_total + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_colored_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'9b6eef9888c8982baaa37918d973e782' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: calculate_registered_customer_colored_print_cost_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.calculate_registered_customer_colored_print_cost_engine(p_customer_id uuid, p_submission_id uuid)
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
  v_base_tier text;
  v_visual_tier text;
  v_tier_label text;
  v_file_count integer;
  v_active_file_count integer;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_page_total numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files jsonb;
  v_page_work jsonb;
  v_pages jsonb;
  v_finishing jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_stock_name text;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock_shared(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_customer_id IS NULL OR p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = p_customer_id
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND service_code = 'colored_print'
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.paper_size IS NULL
     OR v_submission.quantity <= 0
     OR (
       v_submission.colored_paper_stock IS NULL
       AND v_submission.paper_size NOT IN ('short', 'a4', 'long')
     )
     OR (
       v_submission.colored_paper_stock IS NOT NULL
       AND v_submission.paper_size NOT IN ('a4', 'a5')
     ) THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  v_stock_name := CASE v_submission.colored_paper_stock
    WHEN 'c2s_glossy_120' THEN 'C2S Glossy — 120 gsm'
    WHEN 'c2s_glossy_150' THEN 'C2S Glossy — 150 gsm'
    WHEN 'c2s_matte_150' THEN 'C2S Matte — 150 gsm'
    ELSE 'Standard Bond'
  END;

  SELECT
    counts.source_pages,
    counts.printable_pages,
    counts.blank_pages,
    counts.monochrome_pages,
    counts.actual_color_pages
  INTO v_source, v_printable, v_blank, v_mono, v_color
  FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;

  IF v_source IS NULL OR v_printable IS NULL OR v_printable = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'canonical_sha256_hex', file_record.canonical_sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )
  INTO v_file_count, v_active_file_count, v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_file_count <> v_active_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    COALESCE(
      pg_catalog.bool_or(
        CASE WHEN page_record.analysis_payload->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') THEN
          page_record.coverage_tier_id IS NULL OR page_record.colored_coverage_pct IS DISTINCT FROM (page_record.analysis_payload->>'colored_coverage_pct')::numeric OR NOT EXISTS(SELECT 1 FROM public.coverage_tiers t WHERE t.id=page_record.coverage_tier_id AND t.tier_code=page_record.tier_code_snapshot AND t.service_code='colored_print' AND t.is_active) OR NOT public.swiftpress_colored_commercial_evidence_valid(page_record.analysis_payload,page_record.colored_pricing_coverage_pct,page_record.tier_code_snapshot)
        ELSE (
        (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
          page_record.analysis_payload->>'page_classification'
          WHEN 'BLANK' THEN 'blank'
          WHEN 'MONOCHROME' THEN 'bw'
          ELSE 'colored'
        END
        OR page_record.coverage_tier_id IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(
          page_record.analysis_payload->'commercial_coverage_pct'
        ) IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(
            page_record.analysis_payload->'colored_pricing_coverage_pct'
          ) IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR (
          page_record.analysis_payload->>'color_detection_state' = 'UNCERTAIN'
          AND page_record.analysis_payload->>'page_classification' <> 'ACTUAL_COLOR'
        )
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
            OR (page_record.analysis_payload->>'algorithm_version'='colored-printable-color-v5' AND page_record.colored_pricing_coverage_pct <> 0)
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only'
              IS DISTINCT FROM 'false'
          )
        )
      ) END
      ),
      false
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'page_number', page_record.page_number,
        'analysis_payload', page_record.analysis_payload,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence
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
        'colored_coverage_pct', page_record.colored_coverage_pct,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_invalid_evidence, v_page_work, v_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'colored_print'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=page_record.coverage_tier_id
    WHERE file_record.submission_id=p_submission_id
      AND (page_record.analysis_payload->>'algorithm_version'='colored-printable-color-v6' AND (page_record.analysis_payload->>'is_blank' IS DISTINCT FROM CASE WHEN page_record.analysis_payload->>'page_classification'='BLANK' THEN 'true' ELSE 'false' END OR CASE WHEN COALESCE((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((page_record.analysis_payload->'evidence'->>'exact_white_pixel_count') ~ '^[0-9]{1,15}$',false) THEN ((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric <> (page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric+(page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric OR (page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric <> (page_record.analysis_payload->'evidence'->>'exact_white_pixel_count')::numeric+(page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric OR (page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric > (page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric OR ((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric=0 AND page_record.analysis_payload->>'page_classification'<>'BLANK') OR ((page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric>0 AND pg_catalog.round((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric*100/(page_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric,2) IS DISTINCT FROM page_record.colored_pricing_coverage_pct) OR (page_record.analysis_payload->>'page_classification'='BLANK' AND ((page_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric<>0 OR page_record.colored_pricing_coverage_pct<>0)) OR (page_record.analysis_payload->>'page_classification'='MONOCHROME' AND ((page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric<>0 OR (page_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric=0 OR page_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED')) OR (page_record.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (page_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric=0 AND page_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'UNCERTAIN') OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN page_record.analysis_payload->>'page_classification'='BLANK' THEN 'colored_blank' WHEN page_record.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN page_record.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN page_record.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END) OR page_record.analysis_payload->>'colored_tier_code' IS DISTINCT FROM tier_record.tier_code) ELSE true END))
  ) THEN RAISE EXCEPTION 'SwiftPress Colored V6 persisted coverage evidence is invalid' USING ERRCODE='55000'; END IF;

  IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8'))
    AND (SELECT count(DISTINCT p.value->'analysis_payload'->>'algorithm_version') FROM pg_catalog.jsonb_array_elements(v_pages) p)>1 THEN
    RAISE EXCEPTION 'Mixed historical and MR-02 analyses require a consistent policy' USING ERRCODE='55000';
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      page_number integer,
      analysis_payload jsonb,
      colored_pricing_coverage_pct numeric,
      original_file_name text,
      file_sequence integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') THEN
      v_base_tier:=CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text'
        THEN v_page.analysis_payload->>'bw_text_tier_code' ELSE v_page.analysis_payload->>'colored_tier_code' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
      WHERE r.is_active AND t.is_active AND t.tier_code=v_base_tier
      AND r.service_code=CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN 'bw_print' ELSE 'colored_print' END
      AND r.paper_size IS NOT DISTINCT FROM CASE WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN NULL::public.paper_size ELSE v_submission.paper_size END;
      IF NOT FOUND OR (v_base_tier='colored_blank' AND v_rate.amount<>0) THEN RAISE EXCEPTION 'MR-02 page rate unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,
        CASE WHEN v_base_tier='colored_blank' THEN 'Blank' WHEN v_page.analysis_payload->>'commercial_pricing_mode'='bw_text' THEN 'Black text — B&W Base Pricing' ELSE CASE WHEN v_page.analysis_payload->>'algorithm_version'='colored-printable-color-v8' THEN 'Colored content pricing' ELSE 'Colored visual pricing' END END),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification',v_page.analysis_payload->>'page_classification',
        'pricing_family',v_page.analysis_payload->>'commercial_pricing_family','commercial_pricing_mode',v_page.analysis_payload->>'commercial_pricing_mode',
        'commercial_tier_policy',v_page.analysis_payload->>'commercial_tier_policy','tier_code',v_base_tier,'bw_surcharges_applied',false,'production_skipped',v_base_tier='colored_blank'));
      v_provisional:=v_provisional OR v_rate.is_provisional;
      CONTINUE;
    END IF;

    IF v_page.analysis_payload->>'page_classification' = 'BLANK' THEN
      v_base_tier := 'colored_blank';
      v_tier_label := 'Blank';
    ELSIF v_page.analysis_payload->>'page_classification' = 'MONOCHROME' THEN
      v_base_tier := CASE
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 25
          THEN 'bw_minimum'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 50
          THEN 'bw_quarter'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 75
          THEN 'bw_half'
        ELSE 'bw_whole'
      END;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND tier_record.tier_code = v_base_tier
        AND rate_record.is_active
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable'
          USING ERRCODE = '55000';
      END IF;

      IF v_page.analysis_payload->>'visual_only' <> 'true' THEN
        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - Monochrome — B&W Pricing',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'base',
            'classification', 'MONOCHROME',
            'pricing_family', 'bw',
            'bw_tier_code', v_base_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'visual_content_state' = 'DETECTED' THEN
        v_visual_tier := CASE
          WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50
            THEN 'bw_visual_high'
          ELSE 'bw_visual_low'
        END;

        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = v_visual_tier
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W visual surcharge',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'visual_content',
            'classification', 'MONOCHROME',
            'bw_tier_code', v_visual_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'logo_state' = 'DETECTED' THEN
        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = 'bw_logo'
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W logo',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'logo',
            'classification', 'MONOCHROME'
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      CONTINUE;
    ELSE
      v_base_tier := CASE
        WHEN v_page.colored_pricing_coverage_pct <= 17.29 THEN 'colored_minimum'
        WHEN v_page.colored_pricing_coverage_pct <= 26.73 THEN 'colored_quarter'
        WHEN v_page.colored_pricing_coverage_pct <= 40.97 THEN 'colored_medium'
        ELSE 'colored_whole'
      END;
      v_tier_label := CASE v_base_tier
        WHEN 'colored_minimum' THEN 'Minimum Color'
        WHEN 'colored_quarter' THEN 'Quarter Color'
        WHEN 'colored_medium' THEN 'Medium Color'
        ELSE 'Whole Color'
      END;
    END IF;

    SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
    INTO v_rate
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE rate_record.service_code = 'colored_print'
      AND rate_record.paper_size=v_submission.paper_size
      AND tier_record.tier_code = v_base_tier
      AND rate_record.is_active
      AND tier_record.is_active;

    IF NOT FOUND OR (v_base_tier = 'colored_blank' AND v_rate.amount<>0) THEN
      RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable'
        USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'colored_print', v_page.id,
      v_rate.id,
      pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,
        v_page.page_number,
        v_tier_label
      ),
      v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.analysis_payload->>'page_classification',
        'pricing_family', CASE
          WHEN v_base_tier = 'colored_blank' THEN 'blank'
          ELSE 'colored'
        END,
        'colored_tier_code', v_base_tier,
        'colored_pricing_coverage_pct', v_page.colored_pricing_coverage_pct,
        'bw_surcharges_applied', false,
        'production_skipped', v_base_tier = 'colored_blank'
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  FOR v_rate IN
    SELECT
      finishing_item.*,
      rate_record.id AS rate_id,
      rate_record.amount,
      rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_item
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_item.finishing_code
     AND rate_record.is_active
    WHERE finishing_item.submission_id = p_submission_id
    ORDER BY finishing_item.id
  LOOP
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'colored_print',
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
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'),
      0
    ),
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (
        WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
      ),
      0
    )
  INTO v_page_total, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_item) ORDER BY finishing_item.id),
    '[]'::jsonb
  )
  INTO v_finishing
  FROM public.submission_finishing_items AS finishing_item
  WHERE finishing_item.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_source,
      subtotal_amount = v_page_total,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_total + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version', CASE WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v8') THEN 8 WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8')) THEN 7 WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) AS page_record(value) WHERE page_record.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v6') THEN 6 ELSE 5 END,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', CASE WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v8') THEN 'colored-printable-color-v8' WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) p WHERE p.value->'analysis_payload'->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8')) THEN 'colored-printable-color-v7' WHEN EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(v_pages) AS page_record(value) WHERE page_record.value->'analysis_payload'->>'algorithm_version'='colored-printable-color-v6') THEN 'colored-printable-color-v6' ELSE 'colored-printable-color-v5' END,
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'paper_stock', v_submission.colored_paper_stock,
        'paper_stock_display_name', v_stock_name,
        'copies', v_submission.quantity,
        'source_pages_per_copy', v_source,
        'printable_pages_per_copy', v_printable,
        'blank_pages_skipped_per_copy', v_blank,
        'monochrome_pages_per_copy', v_mono,
        'actual_color_pages_per_copy', v_color,
        'files', v_files,
        'page_analyses', v_pages,
        'finishing_items', v_finishing,
        'subtotal_amount', v_page_total,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_total + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_registered_customer_colored_print_cost_preview_engine(
    p_customer_id,
    p_submission_id
  );
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'6909edb83d1d801810c492b186ee671d' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: complete_guest_file_analysis' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.complete_guest_file_analysis(p_analysis_id uuid, p_total_pages integer, p_summary jsonb, p_page_results jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_inserted_page_count bigint;
BEGIN
  IF p_analysis_id IS NULL THEN RAISE EXCEPTION 'SwiftPress analysis identifier must not be NULL' USING ERRCODE='22004'; END IF;
  IF p_total_pages IS NULL OR p_total_pages<=0 THEN RAISE EXCEPTION 'SwiftPress completed analysis requires a positive total page count' USING ERRCODE='22023'; END IF;
  IF p_summary IS NULL OR pg_catalog.jsonb_typeof(p_summary)<>'object' THEN RAISE EXCEPTION 'SwiftPress completed analysis summary must be a JSON object' USING ERRCODE='22023'; END IF;
  IF p_page_results IS NULL OR pg_catalog.jsonb_typeof(p_page_results)<>'array' THEN RAISE EXCEPTION 'SwiftPress page results must be a JSON array' USING ERRCODE='22023'; END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:file-analysis:analysis:'||p_analysis_id::text,0));
  SELECT analysis_record.service_code,file_record.page_count
  INTO v_service_code,v_trusted_page_count
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE analysis_record.id=p_analysis_id
    AND analysis_record.status='processing'::public.analysis_status
    AND analysis_record.engine_version IS NOT NULL
    AND pg_catalog.btrim(analysis_record.engine_version)<>''
    AND analysis_record.service_code=submission_record.service_code
    AND analysis_record.service_code IN('bw_print','colored_print','book_binding')
    AND service_record.requires_afa=true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope='walk_in_temporary'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status='valid'::public.file_validation_status
    AND file_record.page_count>0
    AND submission_record.order_type='walk_in'::public.order_type
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.status='draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp();
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis is not eligible for completion' USING ERRCODE='P0002'; END IF;
  IF p_total_pages<>v_trusted_page_count THEN RAISE EXCEPTION 'SwiftPress analysis total pages do not match the trusted validated page count' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.file_page_analyses AS page_record WHERE page_record.file_analysis_id=p_analysis_id) THEN RAISE EXCEPTION 'SwiftPress processing analysis already has persisted page results' USING ERRCODE='55000'; END IF;

  IF v_service_code='book_binding' THEN
    IF pg_catalog.jsonb_array_length(p_page_results)<>0 THEN RAISE EXCEPTION 'SwiftPress Book Binding analysis cannot contain page classifications' USING ERRCODE='22023'; END IF;
  ELSE
    IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_page_results) AS result_record(value) WHERE pg_catalog.jsonb_typeof(result_record.value)<>'object' OR result_record.value?'tier_code_snapshot' OR result_record.value?'tier_name_snapshot') THEN
      RAISE EXCEPTION 'SwiftPress page results must be objects and cannot supply trusted tier snapshots' USING ERRCODE='22023';
    END IF;
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT parsed_result.page_number)
    INTO v_result_count,v_distinct_page_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer);
    IF v_result_count<>p_total_pages OR v_distinct_page_count<>p_total_pages OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer) WHERE parsed_result.page_number IS NULL OR parsed_result.page_number<1 OR parsed_result.page_number>p_total_pages) THEN
      RAISE EXCEPTION 'SwiftPress page results must contain exactly pages 1 through the trusted page count once each' USING ERRCODE='22023';
    END IF;

    IF v_service_code='colored_print' THEN
      IF (p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8')) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires the current V5/V6 analyzer contract' USING ERRCODE='22023'; END IF;
      IF EXISTS(
        SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(
          coverage_tier_id uuid,colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb
        )
        WHERE parsed_result.coverage_tier_id IS NULL
          OR parsed_result.colored_coverage_pct IS NULL OR parsed_result.colored_coverage_pct NOT BETWEEN 0 AND 100
          OR parsed_result.colored_pricing_coverage_pct IS NULL OR parsed_result.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
          OR pg_catalog.jsonb_typeof(parsed_result.analysis_payload) IS DISTINCT FROM 'object'
          OR parsed_result.analysis_payload->>'algorithm_version' IS DISTINCT FROM p_summary->>'algorithm_version'
          OR parsed_result.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR')
          OR parsed_result.analysis_payload->>'pricing_override' IS NOT NULL
          OR parsed_result.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE parsed_result.analysis_payload->>'page_classification' WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_coverage_pct END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_pricing_coverage_pct END
      ) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires valid V5/V6 standard pricing evidence' USING ERRCODE='22023'; END IF;
    END IF;

    IF p_summary->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') AND (
       p_summary->>'commercial_tier_policy' IS DISTINCT FROM CASE WHEN p_summary->>'algorithm_version'='colored-printable-color-v8' THEN 'colored-v8-mr02-neutral-black-text-v1' ELSE 'colored-v7-mr02-visual-only-bw-text-v1' END OR EXISTS(
       SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) r(coverage_tier_id uuid,colored_pricing_coverage_pct numeric,analysis_payload jsonb)
       LEFT JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
       WHERE r.analysis_payload->>'algorithm_version' IS DISTINCT FROM p_summary->>'algorithm_version' OR NOT public.swiftpress_colored_commercial_evidence_valid(r.analysis_payload,r.colored_pricing_coverage_pct,t.tier_code))) THEN
       RAISE EXCEPTION 'MR-02 Colored commercial evidence is invalid' USING ERRCODE='22023'; END IF;

    IF p_summary->>'algorithm_version'='colored-printable-color-v6' AND EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS result_record(
        coverage_tier_id uuid,colored_pricing_coverage_pct numeric,analysis_payload jsonb)
      LEFT JOIN public.coverage_tiers AS tier_record ON tier_record.id=result_record.coverage_tier_id
      WHERE tier_record.id IS NULL OR (result_record.analysis_payload->>'algorithm_version'='colored-printable-color-v6' AND (result_record.analysis_payload->>'is_blank' IS DISTINCT FROM CASE WHEN result_record.analysis_payload->>'page_classification'='BLANK' THEN 'true' ELSE 'false' END OR CASE WHEN COALESCE((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'exact_white_pixel_count') ~ '^[0-9]{1,15}$',false) THEN ((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric <> (result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric+(result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric OR (result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric <> (result_record.analysis_payload->'evidence'->>'exact_white_pixel_count')::numeric+(result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric OR (result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric > (result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric OR ((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric=0 AND result_record.analysis_payload->>'page_classification'<>'BLANK') OR ((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric>0 AND pg_catalog.round((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric*100/(result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric,2) IS DISTINCT FROM result_record.colored_pricing_coverage_pct) OR (result_record.analysis_payload->>'page_classification'='BLANK' AND ((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric<>0 OR result_record.colored_pricing_coverage_pct<>0)) OR (result_record.analysis_payload->>'page_classification'='MONOCHROME' AND ((result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric<>0 OR (result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric=0 OR result_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED')) OR (result_record.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric=0 AND result_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'UNCERTAIN') OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN result_record.analysis_payload->>'page_classification'='BLANK' THEN 'colored_blank' WHEN result_record.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN result_record.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN result_record.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END) OR result_record.analysis_payload->>'colored_tier_code' IS DISTINCT FROM tier_record.tier_code) ELSE true END))
    ) THEN RAISE EXCEPTION 'SwiftPress Colored V6 rendered coverage evidence is invalid' USING ERRCODE='22023'; END IF;

    SELECT pg_catalog.count(*) INTO v_valid_tier_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(coverage_tier_id uuid)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true;
    IF v_valid_tier_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress every page result requires an active coverage tier for the analysis service' USING ERRCODE='22023'; END IF;

    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT p_analysis_id,parsed_result.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,COALESCE(parsed_result.has_graphic,false),parsed_result.black_coverage_pct,parsed_result.colored_coverage_pct,parsed_result.colored_pricing_coverage_pct,COALESCE(parsed_result.analysis_payload,'{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer,coverage_tier_id uuid,has_graphic boolean,black_coverage_pct numeric(5,2),colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    ORDER BY parsed_result.page_number;
    GET DIAGNOSTICS v_inserted_page_count=ROW_COUNT;
    IF v_inserted_page_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress active coverage-tier configuration changed during page-result persistence' USING ERRCODE='55000'; END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record SET status='completed'::public.analysis_status,total_pages=p_total_pages,summary=p_summary,error_code=NULL,error_message=NULL,completed_at=pg_catalog.now() WHERE analysis_record.id=p_analysis_id AND analysis_record.status='processing'::public.analysis_status;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis state changed concurrently' USING ERRCODE='55000'; END IF;
  RETURN p_analysis_id;
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'d2eb57356280dc9b252576a2196ec977' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: complete_registered_customer_file_analysis' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.complete_registered_customer_file_analysis(p_analysis_id uuid, p_total_pages integer, p_summary jsonb, p_page_results jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_inserted_page_count bigint;
BEGIN
  IF p_analysis_id IS NULL THEN RAISE EXCEPTION 'SwiftPress analysis identifier must not be NULL' USING ERRCODE='22004'; END IF;
  IF p_total_pages IS NULL OR p_total_pages<=0 THEN RAISE EXCEPTION 'SwiftPress completed analysis requires a positive total page count' USING ERRCODE='22023'; END IF;
  IF p_summary IS NULL OR pg_catalog.jsonb_typeof(p_summary)<>'object' THEN RAISE EXCEPTION 'SwiftPress completed analysis summary must be a JSON object' USING ERRCODE='22023'; END IF;
  IF p_page_results IS NULL OR pg_catalog.jsonb_typeof(p_page_results)<>'array' THEN RAISE EXCEPTION 'SwiftPress page results must be a JSON array' USING ERRCODE='22023'; END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:file-analysis:analysis:'||p_analysis_id::text,0));
  SELECT analysis_record.service_code,file_record.page_count
  INTO v_service_code,v_trusted_page_count
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE analysis_record.id=p_analysis_id
    AND analysis_record.status='processing'::public.analysis_status
    AND analysis_record.engine_version IS NOT NULL
    AND pg_catalog.btrim(analysis_record.engine_version)<>''
    AND analysis_record.service_code=submission_record.service_code
    AND analysis_record.service_code IN('bw_print','colored_print','book_binding')
    AND service_record.requires_afa=true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope='registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status='valid'::public.file_validation_status
    AND file_record.page_count>0
    AND submission_record.order_type='registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status='draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis is not eligible for completion' USING ERRCODE='P0002'; END IF;
  IF p_total_pages<>v_trusted_page_count THEN RAISE EXCEPTION 'SwiftPress analysis total pages do not match the trusted validated page count' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.file_page_analyses AS page_record WHERE page_record.file_analysis_id=p_analysis_id) THEN RAISE EXCEPTION 'SwiftPress processing analysis already has persisted page results' USING ERRCODE='55000'; END IF;

  IF v_service_code='book_binding' THEN
    IF pg_catalog.jsonb_array_length(p_page_results)<>0 THEN RAISE EXCEPTION 'SwiftPress Book Binding analysis cannot contain page classifications' USING ERRCODE='22023'; END IF;
  ELSE
    IF EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_page_results) AS result_record(value) WHERE pg_catalog.jsonb_typeof(result_record.value)<>'object' OR result_record.value?'tier_code_snapshot' OR result_record.value?'tier_name_snapshot') THEN
      RAISE EXCEPTION 'SwiftPress page results must be objects and cannot supply trusted tier snapshots' USING ERRCODE='22023';
    END IF;
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT parsed_result.page_number)
    INTO v_result_count,v_distinct_page_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer);
    IF v_result_count<>p_total_pages OR v_distinct_page_count<>p_total_pages OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer) WHERE parsed_result.page_number IS NULL OR parsed_result.page_number<1 OR parsed_result.page_number>p_total_pages) THEN
      RAISE EXCEPTION 'SwiftPress page results must contain exactly pages 1 through the trusted page count once each' USING ERRCODE='22023';
    END IF;

    IF v_service_code='colored_print' THEN
      IF (p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8')) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires the current V5/V6 analyzer contract' USING ERRCODE='22023'; END IF;
      IF EXISTS(
        SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(
          coverage_tier_id uuid,colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb
        )
        WHERE parsed_result.coverage_tier_id IS NULL
          OR parsed_result.colored_coverage_pct IS NULL OR parsed_result.colored_coverage_pct NOT BETWEEN 0 AND 100
          OR parsed_result.colored_pricing_coverage_pct IS NULL OR parsed_result.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
          OR pg_catalog.jsonb_typeof(parsed_result.analysis_payload) IS DISTINCT FROM 'object'
          OR parsed_result.analysis_payload->>'algorithm_version' IS DISTINCT FROM p_summary->>'algorithm_version'
          OR parsed_result.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR')
          OR parsed_result.analysis_payload->>'pricing_override' IS NOT NULL
          OR parsed_result.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE parsed_result.analysis_payload->>'page_classification' WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_coverage_pct END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_pricing_coverage_pct END
      ) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires valid V5/V6 standard pricing evidence' USING ERRCODE='22023'; END IF;
    END IF;

    IF p_summary->>'algorithm_version' IN ('colored-printable-color-v7','colored-printable-color-v8') AND (
       p_summary->>'commercial_tier_policy' IS DISTINCT FROM CASE WHEN p_summary->>'algorithm_version'='colored-printable-color-v8' THEN 'colored-v8-mr02-neutral-black-text-v1' ELSE 'colored-v7-mr02-visual-only-bw-text-v1' END OR EXISTS(
       SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) r(coverage_tier_id uuid,colored_pricing_coverage_pct numeric,analysis_payload jsonb)
       LEFT JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
       WHERE r.analysis_payload->>'algorithm_version' IS DISTINCT FROM p_summary->>'algorithm_version' OR NOT public.swiftpress_colored_commercial_evidence_valid(r.analysis_payload,r.colored_pricing_coverage_pct,t.tier_code))) THEN
       RAISE EXCEPTION 'MR-02 Colored commercial evidence is invalid' USING ERRCODE='22023'; END IF;

    IF p_summary->>'algorithm_version'='colored-printable-color-v6' AND EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS result_record(
        coverage_tier_id uuid,colored_pricing_coverage_pct numeric,analysis_payload jsonb)
      LEFT JOIN public.coverage_tiers AS tier_record ON tier_record.id=result_record.coverage_tier_id
      WHERE tier_record.id IS NULL OR (result_record.analysis_payload->>'algorithm_version'='colored-printable-color-v6' AND (result_record.analysis_payload->>'is_blank' IS DISTINCT FROM CASE WHEN result_record.analysis_payload->>'page_classification'='BLANK' THEN 'true' ELSE 'false' END OR CASE WHEN COALESCE((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count') ~ '^[0-9]{1,15}$',false) AND COALESCE((result_record.analysis_payload->'evidence'->>'exact_white_pixel_count') ~ '^[0-9]{1,15}$',false) THEN ((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric <> (result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric+(result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric OR (result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric <> (result_record.analysis_payload->'evidence'->>'exact_white_pixel_count')::numeric+(result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric OR (result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric > (result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric OR ((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric=0 AND result_record.analysis_payload->>'page_classification'<>'BLANK') OR ((result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric>0 AND pg_catalog.round((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric*100/(result_record.analysis_payload->'evidence'->>'commercial_render_pixel_count')::numeric,2) IS DISTINCT FROM result_record.colored_pricing_coverage_pct) OR (result_record.analysis_payload->>'page_classification'='BLANK' AND ((result_record.analysis_payload->'evidence'->>'commercial_non_white_pixel_count')::numeric<>0 OR result_record.colored_pricing_coverage_pct<>0)) OR (result_record.analysis_payload->>'page_classification'='MONOCHROME' AND ((result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric<>0 OR (result_record.analysis_payload->'evidence'->>'excluded_native_near_black_text_pixel_count')::numeric=0 OR result_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED')) OR (result_record.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (result_record.analysis_payload->'evidence'->>'pricing_qualifying_pixel_count')::numeric=0 AND result_record.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'UNCERTAIN') OR tier_record.tier_code IS DISTINCT FROM (CASE WHEN result_record.analysis_payload->>'page_classification'='BLANK' THEN 'colored_blank' WHEN result_record.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN result_record.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN result_record.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END) OR result_record.analysis_payload->>'colored_tier_code' IS DISTINCT FROM tier_record.tier_code) ELSE true END))
    ) THEN RAISE EXCEPTION 'SwiftPress Colored V6 rendered coverage evidence is invalid' USING ERRCODE='22023'; END IF;

    SELECT pg_catalog.count(*) INTO v_valid_tier_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(coverage_tier_id uuid)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true;
    IF v_valid_tier_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress every page result requires an active coverage tier for the analysis service' USING ERRCODE='22023'; END IF;

    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT p_analysis_id,parsed_result.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,COALESCE(parsed_result.has_graphic,false),parsed_result.black_coverage_pct,parsed_result.colored_coverage_pct,parsed_result.colored_pricing_coverage_pct,COALESCE(parsed_result.analysis_payload,'{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer,coverage_tier_id uuid,has_graphic boolean,black_coverage_pct numeric(5,2),colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    ORDER BY parsed_result.page_number;
    GET DIAGNOSTICS v_inserted_page_count=ROW_COUNT;
    IF v_inserted_page_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress active coverage-tier configuration changed during page-result persistence' USING ERRCODE='55000'; END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record SET status='completed'::public.analysis_status,total_pages=p_total_pages,summary=p_summary,error_code=NULL,error_message=NULL,completed_at=pg_catalog.now() WHERE analysis_record.id=p_analysis_id AND analysis_record.status='processing'::public.analysis_status;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis state changed concurrently' USING ERRCODE='55000'; END IF;
  RETURN p_analysis_id;
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'f79b9802a65f39a1b470748673667b2b' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: confirm_registered_customer_paymongo_payment' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text, p_amount_centavos bigint, p_paid_at timestamp with time zone, p_event_id text, p_livemode boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order_id uuid;
  v_order_reference text;
  v_queue_position integer;
  v_lane public.queue_lane;
  v_customer_name text;
  v_service_name text;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_scanned integer;
  v_color integer;
  v_black numeric; v_balance_order public.orders%ROWTYPE;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary'
      USING ERRCODE = '42501';
  END IF;
  IF p_checkout_session_id IS NULL
     OR p_provider_payment_id IS NULL
     OR p_amount_centavos IS NULL
     OR p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos <= 0 OR p_paid_at IS NULL
     OR p_livemode IS NULL OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id) = '' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_submission FROM public.order_submissions
    WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
  SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF v_payment.method<>'gcash_online' OR v_payment.provider IS DISTINCT FROM 'paymongo'
    OR v_payment.provider_reference IS DISTINCT FROM p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent' USING ERRCODE='55000'; END IF;
  IF v_submission.id IS NULL OR v_submission.order_type<>'registered'
    OR v_submission.guest_session_id IS NOT NULL OR v_submission.configuration_locked_at IS NULL
    OR v_submission.branch_id IS DISTINCT FROM v_payment.branch_id
    OR v_submission.service_code NOT IN ('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing')
    OR v_submission.calculation_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text THEN
    RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment' USING ERRCODE='55000'; END IF;
  -- Identity repetition is idempotent; distinct or late funds remain exceptional receipts.
  IF EXISTS(SELECT 1 FROM public.payments WHERE provider='paymongo' AND status='successful'
       AND metadata->>'provider_payment_id'=p_provider_payment_id)
    OR v_payment.status<>'pending' OR v_payment.exceptional_receipt
    OR v_payment.metadata ? 'noncollectible_resolution_reference'
    OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_submission.id AND closed_at IS NOT NULL)
    OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_submission.id AND status='successful'
       AND (exceptional_receipt OR installment_kind=v_payment.installment_kind))
    OR (v_payment.amount*100)::bigint IS DISTINCT FROM p_amount_centavos
    OR public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,v_payment.installment_kind)
       IS DISTINCT FROM p_amount_centavos THEN
    RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
      p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;
  IF v_payment.installment_kind='balance' THEN
    SELECT * INTO v_balance_order FROM public.orders WHERE submission_id=v_submission.id FOR UPDATE;
    IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL
      OR v_payment.metadata->>'balance_authorized_order_id' IS DISTINCT FROM v_balance_order.id::text
      OR v_payment.metadata->>'balance_authorized_status' IS DISTINCT FROM 'ready_for_claiming'
      OR v_payment.metadata->>'balance_authorized_at' IS NULL
      OR v_submission.payment_arrangement<>'installments' OR NOT EXISTS(SELECT 1 FROM public.payments
        WHERE order_id=v_balance_order.id AND installment_kind='deposit' AND status='successful' AND NOT exceptional_receipt) THEN
      RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
        p_amount_centavos,p_paid_at,p_event_id,p_livemode);
    END IF;
    UPDATE public.payments SET status='successful',order_id=v_balance_order.id,paid_at=p_paid_at,
      metadata=metadata||jsonb_build_object('provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,
        'livemode',p_livemode,'verified_at',clock_timestamp()) WHERE id=v_payment.id;
    RETURN jsonb_build_object('payment_id',v_payment.id,'order_id',v_balance_order.id,
      'order_reference',v_balance_order.order_reference,'status','successful','already_finalized',false);
  END IF;
  IF v_submission.status<>'payment_pending' THEN
    RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
      p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;

  IF v_submission.service_code = 'bw_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.physical_black_coverage_pct
    INTO v_source, v_printable, v_blank, v_black
    FROM public.swiftpress_bw_snapshot_production_counts(
      v_submission.calculation_snapshot
    ) AS counts;
    IF v_printable IS NULL OR v_printable <= 0
       OR v_source IS DISTINCT FROM v_submission.total_pages
       OR v_submission.calculation_snapshot->>'copies'
            IS DISTINCT FROM v_submission.quantity::text
       OR v_submission.calculation_snapshot->>'locked_at' IS NULL THEN
      RAISE EXCEPTION 'SwiftPress B&W production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'colored_print' THEN
    v_snapshot := v_submission.calculation_snapshot;
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.monochrome_pages, counts.scanned_pages, counts.actual_color_pages
    INTO v_source, v_printable, v_blank, v_mono, v_scanned, v_color
    FROM public.swiftpress_colored_snapshot_production_counts(v_snapshot) AS counts;
    IF v_printable IS NULL
       OR NOT (
         (v_snapshot->>'version' = '4'
          AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v4')
         OR (v_snapshot->>'version' = '5'
             AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
         OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR ((v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7') OR (v_snapshot->>'version' = '8' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v8'))
       )
       OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
       OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
       OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
       OR v_snapshot->>'paper_stock_display_name' IS NULL
       OR v_snapshot->>'locked_at' IS NULL
       OR v_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text
       OR (v_snapshot->>'total_amount')::numeric IS DISTINCT FROM v_submission.total_amount
       OR v_submission.total_pages IS DISTINCT FROM v_source
       OR (SELECT pg_catalog.count(*)
           FROM pg_catalog.jsonb_array_elements(v_snapshot->'files') AS snapshot_file(value))
            <> (SELECT pg_catalog.count(*)
                FROM public.order_files AS current_file
                WHERE current_file.submission_id = v_submission.id
                  AND current_file.deleted_at IS NULL)
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_array_elements(v_snapshot->'files') AS snapshot_file(value)
         LEFT JOIN public.order_files AS current_file
           ON current_file.id = (snapshot_file.value->>'file_id')::uuid
          AND current_file.submission_id = v_submission.id
          AND current_file.deleted_at IS NULL
         WHERE current_file.id IS NULL
            OR snapshot_file.value->>'canonical_sha256_hex'
                 IS DISTINCT FROM current_file.canonical_sha256_hex
            OR (snapshot_file.value->>'canonical_page_count')::integer
                 IS DISTINCT FROM current_file.page_count
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'tarpaulin_printing' THEN
    IF v_submission.calculation_snapshot->'files' IS DISTINCT FROM
       pg_catalog.jsonb_build_array(public.swiftpress_tarpaulin_source(v_submission.id))
       OR v_submission.calculation_snapshot->>'service_code' IS DISTINCT FROM 'tarpaulin_printing'
       OR v_submission.calculation_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_submission.calculation_snapshot->'tarpaulin_configuration'->>'quantity' IS DISTINCT FROM v_submission.quantity::text
       OR pg_catalog.jsonb_typeof(v_submission.calculation_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
       OR (SELECT pg_catalog.sum(line_amount) FROM public.submission_cost_items WHERE submission_id=v_submission.id) IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress Tarpaulin locked production snapshot is invalid' USING ERRCODE='55000';
    END IF;
  ELSIF v_submission.service_code = 'photo_print' THEN
    IF NOT public.swiftpress_photo_submission_ready_for_finalization(v_submission.id) THEN
      RAISE EXCEPTION 'SwiftPress Photo production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT full_name INTO v_customer_name FROM public.profiles
  WHERE id = v_submission.customer_id AND role = 'customer' AND is_active;
  SELECT display_name INTO v_service_name FROM public.services
  WHERE code = v_submission.service_code;
  IF v_customer_name IS NULL OR v_service_name IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_lane:=CASE WHEN v_submission.service_code='tarpaulin_printing' THEN 'tarpaulin'::public.queue_lane ELSE 'standard'::public.queue_lane END;
  v_order_id := pg_catalog.gen_random_uuid();
  v_order_reference := 'ORD-' || pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYY')
    || '-' || pg_catalog.upper(pg_catalog.substr(
      pg_catalog.replace(v_order_id::text, '-', ''), 1, 8
    ));
  INSERT INTO public.orders(
    id, order_reference, submission_id, branch_id, customer_id, service_code,
    order_type, status, queue_lane, quantity, paper_size, total_pages,
    total_amount, uses_provisional_configuration, customer_display_name_snapshot,
    service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at
  ) VALUES (
    v_order_id, v_order_reference, v_submission.id, v_submission.branch_id,
    v_submission.customer_id, v_submission.service_code, 'registered', 'confirmed',
    v_lane, v_submission.quantity, v_submission.paper_size,
    v_submission.total_pages, v_submission.total_amount,
    v_submission.uses_provisional_configuration, v_customer_name, v_service_name,
    v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
      'cost_items', (
        SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
        FROM public.submission_cost_items AS item
        WHERE item.submission_id = v_submission.id
      )
    ), p_paid_at, p_paid_at
  );
  UPDATE public.order_files SET order_id = v_order_id
  WHERE submission_id = v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, reason, changed_at
  ) VALUES (
    v_order_id, NULL, 'confirmed', 'payment_gateway',
    'Authoritative PayMongo payment confirmation', p_paid_at
  );
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':' || v_lane::text, 0)
  );
  SELECT COALESCE(pg_catalog.max(position), 0) + 1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id = v_submission.branch_id
    AND queue_lane = v_lane AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
  VALUES (v_order_id, v_submission.branch_id, v_lane, v_queue_position, p_paid_at);
  UPDATE public.payments
  SET status = 'successful', order_id = v_order_id, paid_at = p_paid_at,
      metadata = metadata || pg_catalog.jsonb_build_object(
        'provider_payment_id', p_provider_payment_id,
        'provider_event_id', p_event_id, 'livemode', p_livemode,
        'verified_at', pg_catalog.clock_timestamp()
      )
  WHERE id = v_payment.id;
  UPDATE public.order_submissions SET status = 'converted' WHERE id = v_submission.id;
  INSERT INTO public.notifications(customer_id, order_id, type, title, body, data)
  VALUES (
    v_submission.customer_id, v_order_id, 'confirmed', 'Order confirmed',
    pg_catalog.format(
      CASE WHEN v_payment.installment_kind='deposit' THEN
        'Your down payment for the %s order was verified, and your order was added to the %s queue. The remaining balance is payable when Ready for Claiming.'
      ELSE 'Your %s order has been paid and added to the %s queue.' END,
      v_service_name, CASE WHEN v_lane='tarpaulin' THEN 'Tarpaulin' ELSE 'Standard' END
    ),
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );
  IF v_lane='tarpaulin' THEN
    PERFORM public.swiftpress_tarpaulin_refresh_estimate(v_order_id);
  ELSE
    PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id, 'order_id', v_order_id,
    'order_reference', v_order_reference, 'status', 'successful',
    'already_finalized', false
  );
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.enforce_colored_printable_output()'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'493bbda5102870ad8ac145e19f4d7259' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: enforce_colored_printable_output' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.enforce_colored_printable_output()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_scanned integer;
  v_color integer;
BEGIN
  IF TG_TABLE_NAME = 'order_submissions' THEN
    IF NEW.service_code <> 'colored_print' OR NEW.status <> 'payment_pending' THEN
      RETURN NEW;
    END IF;
    v_submission := NEW;
  ELSIF TG_TABLE_NAME = 'payments' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN
      RETURN NEW;
    END IF;
    SELECT * INTO v_submission
    FROM public.order_submissions
    WHERE id = NEW.submission_id;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL
       OR NEW.service_code <> 'colored_print' THEN
      RETURN NEW;
    END IF;
    SELECT * INTO v_submission
    FROM public.order_submissions
    WHERE id = NEW.submission_id;
  ELSE
    RAISE EXCEPTION 'SwiftPress Colored printable-output guard is misconfigured'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME <> 'order_submissions' AND NOT FOUND THEN
    RETURN NEW;
  END IF;
  IF v_submission.service_code <> 'colored_print' THEN RETURN NEW; END IF;

  v_snapshot := v_submission.calculation_snapshot;
  IF v_submission.configuration_locked_at IS NULL
     OR pg_catalog.jsonb_typeof(v_snapshot) IS DISTINCT FROM 'object'
     OR v_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
     OR (TG_TABLE_NAME = 'order_submissions' AND (
       NOT ((v_snapshot->>'version' = '5' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
         OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR ((v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7') OR (v_snapshot->>'version' = '8' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v8')))
     ))
     OR (TG_TABLE_NAME IN ('payments','orders') AND NOT (
       (v_snapshot->>'version' = '4'
        AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v4')
       OR (v_snapshot->>'version' = '5'
           AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
       OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR ((v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7') OR (v_snapshot->>'version' = '8' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v8'))
     ))
     OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
     OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
     OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
     OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
     OR v_snapshot->>'locked_at' IS NULL
     OR v_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text
     OR pg_catalog.jsonb_typeof(v_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number'
     OR (v_snapshot->>'version' = '4' AND
         pg_catalog.jsonb_typeof(v_snapshot->'scanned_pages_per_copy') IS DISTINCT FROM 'number') THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;

  BEGIN
    v_source := (v_snapshot->>'source_pages_per_copy')::integer;
    v_printable := (v_snapshot->>'printable_pages_per_copy')::integer;
    v_blank := (v_snapshot->>'blank_pages_skipped_per_copy')::integer;
    v_mono := (v_snapshot->>'monochrome_pages_per_copy')::integer;
    v_scanned := CASE WHEN v_snapshot->>'version' = '4'
      THEN (v_snapshot->>'scanned_pages_per_copy')::integer ELSE 0 END;
    v_color := (v_snapshot->>'actual_color_pages_per_copy')::integer;
  EXCEPTION WHEN data_exception OR invalid_text_representation OR numeric_value_out_of_range THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END;

  IF v_printable <= 0
     OR v_source IS DISTINCT FROM v_submission.total_pages
     OR v_source <> v_printable + v_blank
     OR (v_snapshot->>'version' = '4'
         AND v_printable <> v_mono + v_scanned + v_color)
     OR (v_snapshot->>'version' IN ('5','6')
         AND (v_scanned <> 0 OR v_printable <> v_mono + v_color)) THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages,
    counts.monochrome_pages,counts.scanned_pages,counts.actual_color_pages
  INTO v_source,v_printable,v_blank,v_mono,v_scanned,v_color
  FROM public.swiftpress_colored_snapshot_production_counts(v_snapshot) AS counts;

  IF v_source IS NULL OR v_printable IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;
  IF v_printable <= 0
     OR v_source IS DISTINCT FROM v_submission.total_pages
     OR v_source <> v_printable + v_blank
     OR (v_snapshot->>'version' = '4'
         AND v_printable <> v_mono + v_scanned + v_color)
     OR (v_snapshot->>'version' IN ('5','6')
         AND (v_scanned <> 0 OR v_printable <> v_mono + v_color)) THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME = 'payments' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR (NOT NEW.exceptional_receipt AND (NEW.amount*100)::bigint IS DISTINCT FROM
         public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,NEW.installment_kind)) THEN
      RAISE EXCEPTION 'SwiftPress Colored payment snapshot is inconsistent'
        USING ERRCODE = '55000';
    END IF;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR NEW.total_pages IS DISTINCT FROM v_source
       OR NEW.total_amount IS DISTINCT FROM v_submission.total_amount
       OR NEW.quantity IS DISTINCT FROM v_submission.quantity
       OR NEW.paper_size IS DISTINCT FROM v_submission.paper_size THEN
      RAISE EXCEPTION 'SwiftPress Colored order snapshot is inconsistent'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'41e54d1fdcd28df159489bca89b4bc5a' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: get_colored_print_configuration_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.get_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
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
      pg_catalog.bool_or((page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))) AS has_invalid_algorithm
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
      AND file_record.summary ->> 'algorithm_version' IN ('colored-printable-color-v5','colored-printable-color-v6','colored-printable-color-v7','colored-printable-color-v8')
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
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'70a4443bd0a604bf60cc671577ab51e8' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: get_colored_print_cost_preview_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.get_colored_print_cost_preview_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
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
    AND ((submission_record.calculation_snapshot->>'version' = '5'
      AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
     OR (submission_record.calculation_snapshot->>'version' = '6'
      AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
      OR ((submission_record.calculation_snapshot->>'version' = '7' AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v7') OR (submission_record.calculation_snapshot->>'version' = '8' AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v8')))
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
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
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.get_guest_colored_print_analysis_results(uuid,text,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'c2e4012a2693df35f0163d20cd644c30' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: get_guest_colored_print_analysis_results' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.get_guest_colored_print_analysis_results(p_session_id uuid, p_access_token text, p_submission_id uuid)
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
        (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))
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
            OR (page_record.analysis_payload->>'algorithm_version'='colored-printable-color-v5' AND page_record.colored_pricing_coverage_pct <> 0)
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
          'algorithm_version',page_record.analysis_payload->>'algorithm_version',
          'commercial_pricing_mode',page_record.analysis_payload->>'commercial_pricing_mode',
          'commercial_pricing_family',page_record.analysis_payload->>'commercial_pricing_family',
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
      OR (summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))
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
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.get_registered_customer_colored_print_cost_preview_engine(uuid,uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'8aad562e7688dd114206e1b89787d37f' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: get_registered_customer_colored_print_cost_preview_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.get_registered_customer_colored_print_cost_preview_engine(p_customer_id uuid, p_submission_id uuid)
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
    AND ((submission_record.calculation_snapshot->>'version' = '5'
      AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
     OR (submission_record.calculation_snapshot->>'version' = '6'
      AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
      OR ((submission_record.calculation_snapshot->>'version' = '7' AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v7') OR (submission_record.calculation_snapshot->>'version' = '8' AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v8')))
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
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
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.requeue_registered_customer_stale_colored_analyses(uuid)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'0066b6a0ce94b90421a1bb8aa7ae323a' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: requeue_registered_customer_stale_colored_analyses' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.requeue_registered_customer_stale_colored_analyses(p_submission_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored re-analysis requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored re-analysis is unavailable' USING ERRCODE='P0002'; END IF;
  WITH stale AS (
    SELECT a.id FROM public.file_analyses AS a JOIN public.order_files AS f ON f.id=a.file_id
    WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL AND a.service_code='colored_print' AND a.status='completed'
      AND EXISTS(SELECT 1 FROM public.file_page_analyses AS p WHERE p.file_analysis_id=a.id AND ((p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8')) OR p.colored_pricing_coverage_pct IS NULL))
  ), removed AS (DELETE FROM public.file_page_analyses AS p USING stale WHERE p.file_analysis_id=stale.id RETURNING p.file_analysis_id)
  UPDATE public.file_analyses AS a SET status='queued',engine_version=NULL,summary='{}'::jsonb,total_pages=NULL,started_at=NULL,completed_at=NULL,error_code=NULL,error_message=NULL WHERE a.id IN(SELECT id FROM stale);
  GET DIAGNOSTICS v_count=ROW_COUNT;
  RETURN v_count;
END;$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'fa54e1ea233a29b3a20abecfa6b4d791' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: set_colored_print_configuration_engine' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.set_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size public.paper_size, p_paper_stock public.colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_distinct_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF p_paper_size IS NULL
     OR p_quantity IS NULL
     OR p_quantity <= 0
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
     OR p_lamination_targets IS NULL
     OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array'
     OR (p_paper_stock IS NULL AND p_paper_size NOT IN ('short', 'a4', 'long'))
     OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN ('a4', 'a5')) THEN
    RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code = 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) = 0)
     OR (p_finishing_code <> 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) <> 0) THEN
    RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT submission_record.id
  INTO v_submission_id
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
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );

  IF p_finishing_code = 'lamination' THEN
    SELECT
      pg_catalog.count(*),
      pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);

    IF v_target_count <> pg_catalog.jsonb_array_length(p_lamination_targets)
       OR v_distinct_count <> v_target_count
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
           AS target(file_id uuid, page_number integer, quantity integer)
         LEFT JOIN public.order_files AS file_record
           ON file_record.id = target.file_id
          AND file_record.submission_id = v_submission_id
          AND file_record.deleted_at IS NULL
         LEFT JOIN public.file_analyses AS analysis_record
           ON analysis_record.file_id = file_record.id
          AND analysis_record.service_code = 'colored_print'
          AND analysis_record.status = 'completed'
          AND analysis_record.engine_version IS NOT NULL
          AND pg_catalog.btrim(analysis_record.engine_version) <> ''
          AND analysis_record.summary ->> 'algorithm_version' IN ('colored-printable-color-v5','colored-printable-color-v6','colored-printable-color-v7','colored-printable-color-v8')
         LEFT JOIN public.file_page_analyses AS page_record
           ON page_record.file_analysis_id = analysis_record.id
          AND page_record.page_number = target.page_number
         WHERE file_record.id IS NULL
            OR page_record.id IS NULL
            OR (page_record.analysis_payload ->> 'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' AND page_record.analysis_payload ->> 'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6' AND (page_record.analysis_payload ->> 'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7' AND page_record.analysis_payload ->> 'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8'))
            OR page_record.analysis_payload ->> 'is_blank' <> 'false'
            OR target.quantity IS NULL
            OR target.quantity < 1
            OR target.quantity > p_quantity
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items
  WHERE submission_id = v_submission_id;

  IF p_finishing_code = 'staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES (v_submission_id, 'staple', p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code = 'lamination' THEN
    INSERT INTO public.submission_finishing_items(
      submission_id, finishing_code, quantity, target_file_id, target_page_number
    )
    SELECT v_submission_id, 'lamination', target.quantity, target.file_id, target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
  END IF;

  UPDATE public.order_submissions
  SET paper_size = p_paper_size,
      colored_paper_stock = p_paper_stock,
      quantity = p_quantity
  WHERE id = v_submission_id
    AND status = 'draft'
    AND configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration changed concurrently'
      USING ERRCODE = 'PT409';
  END IF;

  RETURN public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.swiftpress_colored_snapshot_production_counts(jsonb)'::regprocedure),chr(13),'');
BEGIN
 IF md5(d)<>'6b8d0d8baeed18b6119f952c2af12fbe' THEN RAISE EXCEPTION 'Unexpected V8 protected baseline: swiftpress_colored_snapshot_production_counts' USING ERRCODE='55000'; END IF;
 EXECUTE $ddl$CREATE OR REPLACE FUNCTION public.swiftpress_colored_snapshot_production_counts(p_snapshot jsonb)
 RETURNS TABLE(source_pages integer, printable_pages integer, blank_pages integer, monochrome_pages integer, scanned_pages integer, actual_color_pages integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_version integer;
  v_algorithm text;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_scanned integer;
  v_color integer;
BEGIN
  IF pg_catalog.jsonb_typeof(p_snapshot) IS DISTINCT FROM 'object'
     OR p_snapshot->>'version' !~ '^[45678]$'
     OR p_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
     OR pg_catalog.jsonb_typeof(p_snapshot->'files') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(p_snapshot->'files') = 0
     OR pg_catalog.jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_items') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'subtotal_amount') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_amount') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'total_amount') IS DISTINCT FROM 'number'
     OR (p_snapshot->>'subtotal_amount')::numeric
          + (p_snapshot->>'finishing_amount')::numeric
          IS DISTINCT FROM (p_snapshot->>'total_amount')::numeric THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  v_version := (p_snapshot->>'version')::integer;
  v_algorithm := p_snapshot->>'algorithm_version';
  IF (v_version = 4 AND v_algorithm IS DISTINCT FROM 'colored-printable-color-v4')
     OR (v_version = 5 AND v_algorithm IS DISTINCT FROM 'colored-printable-color-v5')
     OR (v_version = 6 AND v_algorithm IS DISTINCT FROM 'colored-printable-color-v6')
     OR (v_version = 7 AND (v_algorithm IS DISTINCT FROM 'colored-printable-color-v7' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') p WHERE NOT public.swiftpress_colored_v7_evidence_valid(p.value->'analysis_payload',(p.value->>'colored_pricing_coverage_pct')::numeric,p.value->>'tier_code'))))
     OR (v_version = 8 AND (v_algorithm IS DISTINCT FROM 'colored-printable-color-v8' OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') p WHERE NOT public.swiftpress_colored_v8_evidence_valid(p.value->'analysis_payload',(p.value->>'colored_pricing_coverage_pct')::numeric,p.value->>'tier_code'))))
     OR (v_version = 4 AND pg_catalog.jsonb_typeof(p_snapshot->'scanned_pages_per_copy') IS DISTINCT FROM 'number') THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  v_source := (p_snapshot->>'source_pages_per_copy')::integer;
  v_printable := (p_snapshot->>'printable_pages_per_copy')::integer;
  v_blank := (p_snapshot->>'blank_pages_skipped_per_copy')::integer;
  v_mono := (p_snapshot->>'monochrome_pages_per_copy')::integer;
  v_scanned := CASE WHEN v_version = 4
    THEN (p_snapshot->>'scanned_pages_per_copy')::integer ELSE 0 END;
  v_color := (p_snapshot->>'actual_color_pages_per_copy')::integer;

  IF v_source <= 0 OR v_printable <= 0 OR v_blank < 0 OR v_mono < 0
     OR v_scanned < 0 OR v_color < 0
     OR v_source <> v_printable + v_blank
     OR v_printable <> v_mono + v_scanned + v_color
     OR pg_catalog.jsonb_array_length(p_snapshot->'page_analyses') <> v_source
     OR (v_version = 6 AND NOT EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
       WHERE p.value->'analysis_payload'->>'algorithm_version' = 'colored-printable-color-v6'
     ))
     OR (SELECT COALESCE(pg_catalog.sum((f.value->>'canonical_page_count')::integer),0)
         FROM pg_catalog.jsonb_array_elements(p_snapshot->'files') AS f(value)) <> v_source
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'files') AS f(value)
       WHERE (f.value->>'file_id' ~
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
             ) IS DISTINCT FROM true
          OR f.value->>'canonical_artifact_contract' IS DISTINCT FROM '1'
          OR f.value->>'canonical_mime_type' IS DISTINCT FROM 'application/pdf'
          OR (f.value->>'canonical_sha256_hex' ~ '^[0-9a-f]{64}$')
               IS DISTINCT FROM true
          OR (f.value->>'canonical_object_identity_sha256' ~ '^[0-9a-f]{64}$')
               IS DISTINCT FROM true
          OR COALESCE((f.value->>'canonical_page_count')::integer,0) <= 0
     )
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
       WHERE ((v_version IN (4,5) AND p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM v_algorithm)
          OR (v_version = 7 AND p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v7')
          OR (v_version = 8 AND p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v8')
          OR (v_version = 6
            AND p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
            AND p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v6'))
          OR p.value->'analysis_payload'->>'page_classification' NOT IN
            ('BLANK','SCANNED','MONOCHROME','ACTUAL_COLOR')
          OR (v_version IN (5,6,7,8) AND p.value->'analysis_payload'->>'page_classification' = 'SCANNED')
     )
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'BLANK') <> v_blank
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'MONOCHROME') <> v_mono
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'SCANNED') <> v_scanned
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'ACTUAL_COLOR') <> v_color THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  RETURN QUERY SELECT v_source,v_printable,v_blank,v_mono,v_scanned,v_color;
EXCEPTION WHEN data_exception OR invalid_text_representation OR numeric_value_out_of_range THEN
  RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
    NULL::integer,NULL::integer,NULL::integer;
END;
$function$
$ddl$;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM v8_members_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM v8_members_before))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM v8_schema_before)
 OR EXISTS(SELECT 1 FROM v8_functions_before b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
 RAISE EXCEPTION 'V8 accepting contract leaked authority or changed protected metadata' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
