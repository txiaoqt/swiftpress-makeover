BEGIN;

SET ROLE postgres;

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_colored_submission_production_counts(
  p_submission_id uuid
)
RETURNS TABLE (
  source_pages integer,
  printable_pages integer,
  blank_pages integer,
  monochrome_pages integer,
  actual_color_pages integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  RETURN QUERY
  WITH source_rows AS MATERIALIZED (
    SELECT
      file_record.id AS file_id,
      file_record.page_count AS file_page_count,
      page_record.id AS page_id,
      page_record.analysis_payload,
      page_record.black_coverage_pct,
      page_record.colored_coverage_pct,
      pg_catalog.row_number() OVER (
        PARTITION BY file_record.id
        ORDER BY page_record.page_number NULLS FIRST
      ) AS file_row_number
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
     AND analysis_record.service_code = 'colored_print'
     AND analysis_record.status = 'completed'
    LEFT JOIN public.file_page_analyses AS page_record
      ON page_record.file_analysis_id = analysis_record.id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
  ),
  counts AS (
    SELECT
      pg_catalog.count(*) FILTER (
        WHERE file_row_number = 1
      )::integer AS file_count,
      pg_catalog.sum(file_page_count) FILTER (
        WHERE file_row_number = 1
      )::integer AS source_count,
      pg_catalog.count(page_id)::integer AS page_count,
      pg_catalog.count(page_id) FILTER (
        WHERE analysis_payload->>'page_classification' <> 'BLANK'
      )::integer AS printable_count,
      pg_catalog.count(page_id) FILTER (
        WHERE analysis_payload->>'page_classification' = 'BLANK'
      )::integer AS blank_count,
      pg_catalog.count(page_id) FILTER (
        WHERE analysis_payload->>'page_classification' = 'MONOCHROME'
      )::integer AS mono_count,
      pg_catalog.count(page_id) FILTER (
        WHERE analysis_payload->>'page_classification' IN ('SCANNED', 'ACTUAL_COLOR')
      )::integer AS color_count,
      pg_catalog.count(page_id) FILTER (
        WHERE analysis_payload->>'page_classification'
                NOT IN ('BLANK', 'SCANNED', 'MONOCHROME', 'ACTUAL_COLOR')
           OR pg_catalog.jsonb_typeof(analysis_payload->'is_blank')
                IS DISTINCT FROM 'boolean'
           OR (analysis_payload->>'page_classification' = 'BLANK')
                IS DISTINCT FROM (analysis_payload->>'is_blank' = 'true')
           OR analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
                analysis_payload->>'page_classification'
                WHEN 'BLANK' THEN 'blank'
                WHEN 'SCANNED' THEN 'scanned'
                WHEN 'MONOCHROME' THEN 'bw'
                ELSE 'colored'
              END
           OR black_coverage_pct IS NULL
           OR colored_coverage_pct IS NULL
      )::integer AS invalid_count
    FROM source_rows
  )
  SELECT
    counts.source_count,
    CASE
      WHEN counts.file_count > 0
       AND counts.page_count = counts.source_count
       AND counts.invalid_count = 0
      THEN counts.printable_count
    END,
    CASE
      WHEN counts.file_count > 0
       AND counts.page_count = counts.source_count
       AND counts.invalid_count = 0
      THEN counts.blank_count
    END,
    CASE
      WHEN counts.file_count > 0
       AND counts.page_count = counts.source_count
       AND counts.invalid_count = 0
      THEN counts.mono_count
    END,
    CASE
      WHEN counts.file_count > 0
       AND counts.page_count = counts.source_count
       AND counts.invalid_count = 0
      THEN counts.color_count
    END
  FROM counts;
END;
$function$;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_colored_print_cost(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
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
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Colored costing requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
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
        page_record.analysis_payload->>'algorithm_version'
          IS DISTINCT FROM 'colored-printable-color-v5'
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
            OR page_record.colored_pricing_coverage_pct <> 0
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
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'target_file_id', v_rate.target_file_id,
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
        WHERE item_type IN ('staple', 'folder', 'lamination')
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
        'version', 5,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', 'colored-printable-color-v5',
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

  RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
END;
$function$;

SET ROLE postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner FROM postgres
GRANTED BY postgres;

RESET ROLE;

COMMIT;
