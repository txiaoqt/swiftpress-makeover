BEGIN;

-- B&W v8 owns a new surcharge family so the frozen Colored V5 monochrome
-- compatibility path can continue using the historical LOW/HIGH rate rows.
INSERT INTO public.coverage_tiers (
  service_code, tier_code, display_name, trigger_type,
  minimum_coverage_pct, maximum_coverage_pct, sort_order, is_provisional
)
VALUES
  ('bw_print', 'bw_visual_quarter', 'Visual Surcharge - Quarter', 'graphic_presence', NULL, NULL, 53, false),
  ('bw_print', 'bw_visual_medium', 'Visual Surcharge - Medium', 'graphic_presence', NULL, NULL, 54, false),
  ('bw_print', 'bw_visual_whole', 'Visual Surcharge - Whole', 'graphic_presence', NULL, NULL, 55, false)
ON CONFLICT (service_code, tier_code) DO NOTHING;

INSERT INTO public.document_print_rates (
  service_code, paper_size, coverage_tier_id, amount, is_provisional
)
SELECT 'bw_print', NULL, tier_record.id, configured.amount, false
FROM (VALUES
  ('bw_visual_quarter', 1.00::numeric),
  ('bw_visual_medium', 2.00::numeric),
  ('bw_visual_whole', 3.00::numeric)
) AS configured(tier_code, amount)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code='bw_print'
 AND tier_record.tier_code=configured.tier_code
WHERE NOT EXISTS (
  SELECT 1
  FROM public.document_print_rates AS existing_rate
  WHERE existing_rate.service_code='bw_print'
    AND existing_rate.paper_size IS NULL
    AND existing_rate.coverage_tier_id=tier_record.id
    AND existing_rate.is_active
);

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_bw_print_cost(p_submission_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path=pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_file_count integer;
  v_total_pages integer;
  v_page_subtotal numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files_snapshot jsonb;
  v_pages_snapshot jsonb;
  v_finishing_snapshot jsonb;
  v_provisional boolean:=false;
  v_description text;
  v_visual_tier_code text;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W costing requires an active Registered Customer profile'
      USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions
  WHERE id=p_submission_id
    AND customer_id=public.current_profile_id()
    AND order_type='registered'
    AND guest_session_id IS NULL
    AND service_code='bw_print'
    AND status='draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity<=0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing'
      USING ERRCODE='P0002';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    pg_catalog.sum(file_record.page_count)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id',file_record.id,
        'file_sequence',file_record.file_sequence,
        'original_file_name',file_record.original_file_name,
        'sha256_hex',file_record.sha256_hex,
        'page_count',file_record.page_count,
        'analysis_id',analysis_record.id,
        'analysis_engine_version',analysis_record.engine_version,
        'analysis_completed_at',analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    )
  INTO v_file_count,v_total_pages,v_files_snapshot
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id=file_record.id
   AND analysis_record.service_code='bw_print'
   AND analysis_record.status='completed'
   AND analysis_record.total_pages=file_record.page_count
   AND analysis_record.summary->>'algorithm_version'='bw-printable-visual-v8'
  WHERE file_record.submission_id=p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status='valid'
    AND file_record.sha256_hex IS NOT NULL;

  IF v_file_count IS NULL OR v_file_count=0 OR v_total_pages IS NULL
     OR v_file_count<>(
       SELECT pg_catalog.count(*)
       FROM public.order_files
       WHERE submission_id=p_submission_id AND deleted_at IS NULL
     )
     OR v_total_pages<>(
       SELECT pg_catalog.count(*)
       FROM public.file_page_analyses AS page_record
       JOIN public.file_analyses AS analysis_record
         ON analysis_record.id=page_record.file_analysis_id
       JOIN public.order_files AS file_record
         ON file_record.id=analysis_record.file_id
       WHERE file_record.submission_id=p_submission_id
     ) THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 analysis is incomplete'
      USING ERRCODE='55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record
      ON file_record.id=analysis_record.file_id
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id=page_record.coverage_tier_id
    WHERE file_record.submission_id=p_submission_id
      AND (
        page_record.black_coverage_pct IS NULL
        OR page_record.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v8'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean'
        OR page_record.analysis_payload->>'visual_content_state' IS NULL
        OR page_record.analysis_payload->>'visual_content_state' NOT IN ('DETECTED','NOT_DETECTED')
        OR page_record.analysis_payload->>'logo_state' IS NULL
        OR page_record.analysis_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
        OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
        OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
        OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100
        OR (
          page_record.analysis_payload->>'logo_state'='DETECTED'
          AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric<=0
        )
        OR (
          page_record.analysis_payload->>'logo_state'<>'DETECTED'
          AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric<>0
        )
        OR (
          page_record.analysis_payload->>'is_blank'='true'
          AND (
            tier_record.tier_code<>'bw_blank'
            OR tier_record.trigger_type<>'blank_content'
            OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<>0
            OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric<>0
            OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric<>0
            OR page_record.analysis_payload->>'visual_only'<>'false'
            OR page_record.analysis_payload->>'visual_content_state'<>'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'<>'NOT_DETECTED'
          )
        )
        OR (
          page_record.analysis_payload->>'is_blank'='false'
          AND (
            tier_record.tier_code NOT IN ('bw_minimum','bw_quarter','bw_half','bw_whole')
            OR tier_record.trigger_type<>'percentage_range'
            OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
               NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
          )
        )
        OR (
          page_record.analysis_payload->>'visual_only'='true'
          AND (
            page_record.analysis_payload->>'visual_content_state'<>'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          )
        )
        OR (
          page_record.analysis_payload->>'visual_only'='false'
          AND CASE
            WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<=8.57 THEN
              page_record.analysis_payload->>'visual_content_state'<>'NOT_DETECTED'
              OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<=13.29 THEN
              page_record.analysis_payload->>'visual_content_state'<>'DETECTED'
              OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'QUARTER_VISUAL'
            WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric<=19.95 THEN
              page_record.analysis_payload->>'visual_content_state'<>'DETECTED'
              OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'MEDIUM_VISUAL'
            ELSE
              page_record.analysis_payload->>'visual_content_state'<>'DETECTED'
              OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'WHOLE_VISUAL'
          END
        )
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 pricing evidence is incomplete or inconsistent'
      USING ERRCODE='55000';
  END IF;

  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;

  FOR v_page IN
    SELECT page_record.*,file_record.original_file_name,file_record.file_sequence
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record
      ON file_record.id=analysis_record.file_id
    WHERE file_record.submission_id=p_submission_id
    ORDER BY file_record.file_sequence,page_record.page_number
  LOOP
    IF v_page.analysis_payload->>'is_blank'='true' THEN
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id=v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code='bw_blank'
        AND tier_record.trigger_type='blank_content';
      IF NOT FOUND OR v_rate.amount<>0 THEN
        RAISE EXCEPTION 'SwiftPress B&W Blank rate is unavailable or inconsistent'
          USING ERRCODE='55000';
      END IF;
      v_description:=pg_catalog.format(
        '%s - Page %s - Blank',v_page.original_file_name,v_page.page_number
      );
    ELSE
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id=v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code IN ('bw_minimum','bw_quarter','bw_half','bw_whole');
      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W base price rate is unavailable'
          USING ERRCODE='55000';
      END IF;
      v_description:=pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,v_page.page_number,v_page.tier_name_snapshot
      );
    END IF;

    INSERT INTO public.submission_cost_items(
      submission_id,item_type,service_code,file_page_analysis_id,
      document_print_rate_id,description,quantity,unit_amount,
      is_provisional_snapshot,metadata
    )
    VALUES(
      p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
      v_description,v_submission.quantity,v_rate.amount,v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component','base',
        'classification',v_page.tier_code_snapshot,
        'coverage_pct',(v_page.analysis_payload->>'commercial_coverage_pct')::numeric,
        'coverage_basis',CASE
          WHEN v_page.analysis_payload->>'is_blank'='true' THEN 'blank'
          WHEN v_page.analysis_payload->>'visual_only'='true' THEN 'visual_only'
          ELSE 'text'
        END,
        'file_sequence',v_page.file_sequence,
        'page_number',v_page.page_number
      )
    );
    v_provisional:=v_provisional OR v_rate.is_provisional;

    IF v_page.analysis_payload->>'is_blank'='false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code:=CASE v_page.analysis_payload->>'visual_surcharge_tier'
        WHEN 'QUARTER_VISUAL' THEN 'bw_visual_quarter'
        WHEN 'MEDIUM_VISUAL' THEN 'bw_visual_medium'
        WHEN 'WHOLE_VISUAL' THEN 'bw_visual_whole'
        ELSE NULL
      END;
      IF v_visual_tier_code IS NULL THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge classification is invalid'
          USING ERRCODE='55000';
      END IF;
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code=v_visual_tier_code
        AND tier_record.is_active;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge rate is unavailable'
          USING ERRCODE='55000';
      END IF;
      INSERT INTO public.submission_cost_items(
        submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,
        is_provisional_snapshot,metadata
      )
      VALUES(
        p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format(
          '%s - Page %s - %s surcharge',
          v_page.original_file_name,v_page.page_number,
          CASE v_visual_tier_code
            WHEN 'bw_visual_quarter' THEN 'Quarter visual'
            WHEN 'bw_visual_medium' THEN 'Medium visual'
            ELSE 'Whole visual'
          END
        ),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component','visual_content',
          'visual_tier',v_page.analysis_payload->>'visual_surcharge_tier',
          'coverage_pct',(v_page.analysis_payload->>'visual_content_union_pct')::numeric
        )
      );
      v_provisional:=v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'is_blank'='false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code='bw_logo'
        AND tier_record.is_active;
      IF NOT FOUND OR v_rate.amount<>2.00 THEN
        RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable or inconsistent'
          USING ERRCODE='55000';
      END IF;
      INSERT INTO public.submission_cost_items(
        submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,
        is_provisional_snapshot,metadata
      )
      VALUES(
        p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format(
          '%s - Page %s - Logo',v_page.original_file_name,v_page.page_number
        ),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component','logo',
          'coverage_pct',(v_page.analysis_payload->>'logo_coverage_pct')::numeric
        )
      );
      v_provisional:=v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id=p_submission_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code=finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable'
      USING ERRCODE='55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*,rate_record.id AS rate_id,
      rate_record.amount,rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code=finishing_record.finishing_code
     AND rate_record.is_active
    WHERE finishing_record.submission_id=p_submission_id
    ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(
      submission_id,item_type,service_code,finishing_rate_id,
      description,quantity,unit_amount,is_provisional_snapshot,metadata
    )
    VALUES(
      p_submission_id,v_rate.finishing_code::public.cost_item_type,'bw_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number)
      END,
      v_rate.quantity,v_rate.amount,v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'target_file_id',v_rate.target_file_id,
        'target_page_number',v_rate.target_page_number
      )
    );
    v_provisional:=v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type='document_page'),0),
    COALESCE(pg_catalog.sum(line_amount) FILTER (
      WHERE item_type IN ('staple','folder','lamination')
    ),0)
  INTO v_page_subtotal,v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id=p_submission_id;

  SELECT pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'file_id',file_record.id,
      'file_sequence',file_record.file_sequence,
      'page_number',page_record.page_number,
      'tier_code',page_record.tier_code_snapshot,
      'tier_name',page_record.tier_name_snapshot,
      'black_coverage_pct',page_record.black_coverage_pct,
      'analysis_payload',page_record.analysis_payload
    ) ORDER BY file_record.file_sequence,page_record.page_number
  )
  INTO v_pages_snapshot
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id=page_record.file_analysis_id
  JOIN public.order_files AS file_record
    ON file_record.id=analysis_record.file_id
  WHERE file_record.submission_id=p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
    ),
    '[]'::jsonb
  )
  INTO v_finishing_snapshot
  FROM public.submission_finishing_items AS finishing_record
  WHERE finishing_record.submission_id=p_submission_id;

  UPDATE public.order_submissions
  SET total_pages=v_total_pages,
      subtotal_amount=v_page_subtotal,
      finishing_amount=v_finishing_total,
      addon_amount=0,
      total_amount=v_page_subtotal+v_finishing_total,
      uses_provisional_configuration=v_provisional,
      calculation_snapshot=pg_catalog.jsonb_build_object(
        'version',4,
        'calculated_at',pg_catalog.clock_timestamp(),
        'service_code','bw_print',
        'algorithm_version','bw-printable-visual-v8',
        'branch_id',v_submission.branch_id,
        'paper_size',v_submission.paper_size,
        'copies',v_submission.quantity,
        'total_pages_per_copy',v_total_pages,
        'files',v_files_snapshot,
        'page_analyses',v_pages_snapshot,
        'finishing_items',v_finishing_snapshot,
        'subtotal_amount',v_page_subtotal,
        'finishing_amount',v_finishing_total,
        'total_amount',v_page_subtotal+v_finishing_total
      )
  WHERE id=p_submission_id;

  RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
END;
$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
