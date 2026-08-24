BEGIN;

ALTER TABLE public.document_print_rates
  DROP CONSTRAINT document_print_rates_amount_positive_check;

ALTER TABLE public.document_print_rates
  ADD CONSTRAINT document_print_rates_amount_nonnegative_check
  CHECK (amount >= 0);

GRANT SELECT (coverage_tier_id, service_code, amount)
ON TABLE public.document_print_rates
TO swiftpress_function_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;

GRANT swiftpress_function_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.validate_document_rate()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  tier_service_code text;
  tier_trigger_type public.coverage_trigger;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:blank-rate-tier:' || NEW.coverage_tier_id::text,
      0
    )
  );

  SELECT tier_record.service_code, tier_record.trigger_type
  INTO tier_service_code, tier_trigger_type
  FROM public.coverage_tiers AS tier_record
  WHERE tier_record.id = NEW.coverage_tier_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'referenced coverage tier does not exist';
  END IF;

  IF tier_service_code <> NEW.service_code THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'document rate service must match the referenced coverage tier service';
  END IF;

  IF NEW.amount = 0
    AND tier_trigger_type <> 'blank_content'::public.coverage_trigger
  THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'a zero document rate requires a blank-content coverage tier';
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.validate_document_rate() IS
  'Requires matching document-rate/tier services and permits zero only for blank-content tiers.';

CREATE OR REPLACE FUNCTION public.validate_coverage_range()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:blank-rate-tier:' || NEW.id::text,
      0
    )
  );

  IF NEW.is_active
    AND NEW.trigger_type = 'percentage_range'::public.coverage_trigger
  THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'swiftpress:coverage-range:' || NEW.service_code,
        0
      )
    );

    IF EXISTS (
      SELECT 1
      FROM public.coverage_tiers AS existing_tier
      WHERE existing_tier.service_code = NEW.service_code
        AND existing_tier.is_active
        AND existing_tier.trigger_type = 'percentage_range'::public.coverage_trigger
        AND existing_tier.id <> NEW.id
        AND NEW.minimum_coverage_pct <= existing_tier.maximum_coverage_pct
        AND NEW.maximum_coverage_pct >= existing_tier.minimum_coverage_pct
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'active percentage coverage ranges cannot overlap for the same service';
    END IF;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.document_print_rates AS rate_record
    WHERE rate_record.coverage_tier_id = NEW.id
      AND rate_record.amount = 0
      AND (
        NEW.trigger_type <> 'blank_content'::public.coverage_trigger
        OR rate_record.service_code <> NEW.service_code
      )
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'a tier referenced by a zero document rate must remain a matching blank-content tier';
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.validate_coverage_range() IS
  'Prevents overlapping active percentage ranges and protects zero-rate blank-content tier integrity.';

REVOKE ALL ON FUNCTION public.validate_document_rate()
FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.validate_coverage_range()
FROM PUBLIC, anon, authenticated, service_role;

ALTER FUNCTION public.validate_document_rate()
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.validate_coverage_range()
OWNER TO swiftpress_function_owner;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

INSERT INTO public.coverage_tiers (
  service_code, tier_code, display_name, trigger_type,
  minimum_coverage_pct, maximum_coverage_pct, sort_order,
  is_active, is_provisional
)
VALUES (
  'bw_print', 'bw_blank', 'Blank', 'blank_content',
  NULL, NULL, 5, true, false
);

INSERT INTO public.document_print_rates (
  service_code, paper_size, coverage_tier_id, amount,
  is_active, is_provisional
)
SELECT 'bw_print', NULL, tier_record.id, 0.00, true, false
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'bw_print'
  AND tier_record.tier_code = 'bw_blank';

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_bw_print_analysis_results(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id, 'service_code', submission_record.service_code,
    'files', COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id',file_record.id,'file_sequence',file_record.file_sequence,
      'original_file_name',file_record.original_file_name,'validation_status',file_record.validation_status,
      'analysis',CASE WHEN analysis_record.id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
        'status',analysis_record.status,'total_pages',analysis_record.total_pages,
        'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'page_number',page_record.page_number,'tier_code_snapshot',page_record.tier_code_snapshot,
          'tier_name_snapshot',page_record.tier_name_snapshot,'has_graphic',page_record.has_graphic,
          'black_coverage_pct',page_record.black_coverage_pct,
          'is_blank',page_record.analysis_payload->'is_blank',
          'commercial_coverage_pct',page_record.analysis_payload->'commercial_coverage_pct',
          'visual_content_state',page_record.analysis_payload->>'visual_content_state',
          'visual_content_union_pct',page_record.analysis_payload->'visual_content_union_pct',
          'visual_only',page_record.analysis_payload->'visual_only',
          'logo_state',page_record.analysis_payload->>'logo_state'
        ) ORDER BY page_record.page_number) FROM public.file_page_analyses AS page_record
          WHERE page_record.file_analysis_id=analysis_record.id),'[]'::jsonb)
      ) END
    ) ORDER BY file_record.file_sequence)
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
    WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.service_code='bw_print' AND submission_record.order_type='registered'
    AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W analysis is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_bw_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE; v_page record; v_rate record;
  v_file_count integer; v_total_pages integer; v_page_subtotal numeric(12,2); v_finishing_total numeric(12,2);
  v_files_snapshot jsonb; v_pages_snapshot jsonb; v_finishing_snapshot jsonb; v_provisional boolean := false;
  v_description text; v_visual_tier_code text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W costing requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_submission FROM public.order_submissions
  WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered'
    AND guest_session_id IS NULL AND service_code='bw_print' AND status='draft'
    AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity<=0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing' USING ERRCODE='P0002';
  END IF;

  SELECT pg_catalog.count(*)::integer,pg_catalog.sum(file_record.page_count)::integer,
    pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,
      'sha256_hex',file_record.sha256_hex,'page_count',file_record.page_count,'analysis_id',analysis_record.id,
      'analysis_engine_version',analysis_record.engine_version,'analysis_completed_at',analysis_record.completed_at
    ) ORDER BY file_record.file_sequence)
  INTO v_file_count,v_total_pages,v_files_snapshot
  FROM public.order_files AS file_record JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
   AND analysis_record.status='completed' AND analysis_record.total_pages=file_record.page_count
  WHERE file_record.submission_id=p_submission_id AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL AND file_record.validation_status='valid'
    AND file_record.sha256_hex IS NOT NULL;
  IF v_file_count IS NULL OR v_file_count=0 OR v_total_pages IS NULL
    OR v_file_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL)
    OR v_total_pages<>(SELECT pg_catalog.count(*) FROM public.file_page_analyses AS page_record
      JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
      JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
      WHERE file_record.submission_id=p_submission_id) THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=page_record.coverage_tier_id
    WHERE file_record.submission_id=p_submission_id
      AND (
        page_record.black_coverage_pct IS NULL
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean'
        OR page_record.analysis_payload->>'visual_content_state' IS NULL
        OR page_record.analysis_payload->>'visual_content_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
        OR page_record.analysis_payload->>'logo_state' IS NULL
        OR page_record.analysis_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
        OR CASE
          WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')='number'
            THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
          ELSE true
        END
        OR CASE
          WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct')='number' THEN
            (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
            OR (page_record.analysis_payload->>'visual_content_state'='DETECTED'
              AND (page_record.analysis_payload->>'visual_content_union_pct')::numeric < 30.00)
            OR (page_record.analysis_payload->>'visual_content_state'='NOT_DETECTED'
              AND (page_record.analysis_payload->>'visual_content_union_pct')::numeric >= 30.00)
          ELSE true
        END
        OR (page_record.analysis_payload->>'is_blank'='true' AND (
          tier_record.tier_code<>'bw_blank'
          OR tier_record.trigger_type<>'blank_content'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric<>0.00
          OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric<>0.00
          OR page_record.analysis_payload->>'visual_only'<>'false'
          OR page_record.analysis_payload->>'visual_content_state'<>'NOT_DETECTED'
          OR page_record.analysis_payload->>'logo_state'<>'NOT_DETECTED'
        ))
        OR (page_record.analysis_payload->>'is_blank'='false' AND (
          tier_record.tier_code='bw_blank'
          OR (page_record.analysis_payload->>'visual_only'='true' AND tier_record.tier_code<>'bw_visual_content')
          OR (page_record.analysis_payload->>'visual_only'='false' AND (
            tier_record.trigger_type<>'percentage_range'
            OR CASE
              WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')='number'
                THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
              ELSE true
            END
          ))
        ))
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis evidence is incomplete or inconsistent' USING ERRCODE='55000';
  END IF;

  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  FOR v_page IN
    SELECT page_record.*,file_record.original_file_name,file_record.file_sequence
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    WHERE file_record.submission_id=p_submission_id ORDER BY file_record.file_sequence,page_record.page_number
  LOOP
    IF v_page.analysis_payload->>'is_blank'='true' THEN
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id=v_page.coverage_tier_id AND rate_record.is_active=true
        AND tier_record.is_active=true AND tier_record.tier_code='bw_blank'
        AND tier_record.trigger_type='blank_content';
      IF NOT FOUND OR v_rate.amount<>0.00 THEN
        RAISE EXCEPTION 'SwiftPress B&W Blank rate is unavailable or inconsistent' USING ERRCODE='55000';
      END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format('%s - Page %s - Blank',v_page.original_file_name,v_page.page_number),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,
        pg_catalog.jsonb_build_object('component','base','classification','bw_blank',
          'file_sequence',v_page.file_sequence,'page_number',v_page.page_number));
      v_provisional := v_provisional OR v_rate.is_provisional;
    ELSIF v_page.analysis_payload->>'visual_only'='true' THEN
      IF v_page.tier_code_snapshot<>'bw_visual_content' THEN RAISE EXCEPTION 'SwiftPress B&W visual-only tier is inconsistent' USING ERRCODE='55000'; END IF;
    ELSE
      IF v_page.tier_code_snapshot NOT IN ('bw_minimum','bw_quarter','bw_half','bw_whole') THEN RAISE EXCEPTION 'SwiftPress B&W base tier is inconsistent' USING ERRCODE='55000'; END IF;
      v_description := pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,v_page.tier_name_snapshot);
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id=v_page.coverage_tier_id AND rate_record.is_active=true
        AND tier_record.is_active=true;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W page rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,v_description,v_submission.quantity,
        v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','file_sequence',v_page.file_sequence,'page_number',v_page.page_number));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'is_blank'='false'
      AND v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code := CASE
        WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50.00 THEN 'bw_visual_high'
        ELSE 'bw_visual_low'
      END;
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL AND rate_record.is_active
        AND tier_record.tier_code=v_visual_tier_code AND tier_record.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,
          CASE v_visual_tier_code WHEN 'bw_visual_high' THEN 'High visual content' ELSE 'Low visual content' END),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,
        pg_catalog.jsonb_build_object('component','visual_content','visual_tier',
          CASE v_visual_tier_code WHEN 'bw_visual_high' THEN 'HIGH' ELSE 'LOW' END));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
    IF v_page.analysis_payload->>'is_blank'='false'
      AND v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL AND rate_record.is_active
        AND tier_record.tier_code='bw_logo' AND tier_record.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format('%s - Page %s - Logo',v_page.original_file_name,v_page.page_number),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','logo'));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id=p_submission_id
      AND NOT EXISTS (
        SELECT 1 FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code=finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable' USING ERRCODE='55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*,rate_record.id AS rate_id,rate_record.amount,rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record ON rate_record.finishing_code=finishing_record.finishing_code AND rate_record.is_active
    WHERE finishing_record.submission_id=p_submission_id ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,finishing_rate_id,
      description,quantity,unit_amount,is_provisional_snapshot,metadata)
    VALUES(p_submission_id,v_rate.finishing_code::public.cost_item_type,'bw_print',v_rate.rate_id,
      CASE v_rate.finishing_code WHEN 'staple' THEN 'Staple' WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number) END,
      v_rate.quantity,v_rate.amount,v_rate.is_provisional,
      pg_catalog.jsonb_build_object('target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number));
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type='document_page'),0),
         COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type IN ('staple','folder','lamination')),0)
  INTO v_page_subtotal,v_finishing_total FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'file_id',file_record.id,'file_sequence',file_record.file_sequence,'page_number',page_record.page_number,
    'tier_code',page_record.tier_code_snapshot,'tier_name',page_record.tier_name_snapshot,
    'black_coverage_pct',page_record.black_coverage_pct,'analysis_payload',page_record.analysis_payload
  ) ORDER BY file_record.file_sequence,page_record.page_number)
  INTO v_pages_snapshot FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id WHERE file_record.submission_id=p_submission_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id),'[]'::jsonb)
  INTO v_finishing_snapshot FROM public.submission_finishing_items AS finishing_record WHERE finishing_record.submission_id=p_submission_id;

  UPDATE public.order_submissions SET total_pages=v_total_pages,subtotal_amount=v_page_subtotal,
    finishing_amount=v_finishing_total,addon_amount=0,total_amount=v_page_subtotal+v_finishing_total,
    uses_provisional_configuration=v_provisional,
    calculation_snapshot=pg_catalog.jsonb_build_object('version',3,'calculated_at',pg_catalog.clock_timestamp(),
      'service_code','bw_print','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,
      'copies',v_submission.quantity,'total_pages_per_copy',v_total_pages,'files',v_files_snapshot,
      'page_analyses',v_pages_snapshot,'finishing_items',v_finishing_snapshot,
      'subtotal_amount',v_page_subtotal,'finishing_amount',v_finishing_total,'total_amount',v_page_subtotal+v_finishing_total)
  WHERE id=p_submission_id;
  RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.calculate_registered_customer_bw_print_cost(uuid)
FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.calculate_registered_customer_bw_print_cost(uuid)
TO authenticated;
ALTER FUNCTION public.calculate_registered_customer_bw_print_cost(uuid)
OWNER TO swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
TO authenticated;
ALTER FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
OWNER TO swiftpress_registered_order_owner;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
