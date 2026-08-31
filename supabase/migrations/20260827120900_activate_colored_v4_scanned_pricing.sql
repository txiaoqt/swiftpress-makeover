BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.complete_registered_customer_file_analysis(
  p_analysis_id uuid,
  p_total_pages integer,
  p_summary jsonb,
  p_page_results jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog
AS $function$
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_scanned_count bigint;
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
      IF p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v4' THEN RAISE EXCEPTION 'SwiftPress Colored completion requires the current v4 analyzer contract' USING ERRCODE='22023'; END IF;
      IF EXISTS(
        SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(
          coverage_tier_id uuid,colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb
        )
        WHERE parsed_result.colored_coverage_pct IS NULL OR parsed_result.colored_coverage_pct NOT BETWEEN 0 AND 100
          OR parsed_result.colored_pricing_coverage_pct IS NULL OR parsed_result.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
          OR pg_catalog.jsonb_typeof(parsed_result.analysis_payload) IS DISTINCT FROM 'object'
          OR parsed_result.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v4'
          OR parsed_result.analysis_payload->>'page_classification' NOT IN('BLANK','SCANNED','MONOCHROME','ACTUAL_COLOR')
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_coverage_pct END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_pricing_coverage_pct END
          OR (parsed_result.analysis_payload->>'page_classification'='SCANNED' AND (parsed_result.coverage_tier_id IS NOT NULL OR parsed_result.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR parsed_result.analysis_payload->>'scan_state' IS DISTINCT FROM 'DETECTED' OR parsed_result.analysis_payload->>'pricing_override' IS DISTINCT FROM 'SCANNED_FIXED' OR parsed_result.analysis_payload->>'pricing_family' IS DISTINCT FROM 'scanned'))
          OR (parsed_result.analysis_payload->>'page_classification'<>'SCANNED' AND parsed_result.coverage_tier_id IS NULL)
      ) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires valid v4 pricing evidence' USING ERRCODE='22023'; END IF;
    END IF;

    SELECT pg_catalog.count(*) INTO v_scanned_count FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(analysis_payload jsonb) WHERE parsed_result.analysis_payload->>'page_classification'='SCANNED';
    SELECT pg_catalog.count(*) INTO v_valid_tier_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(coverage_tier_id uuid,analysis_payload jsonb)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    WHERE parsed_result.analysis_payload->>'page_classification' IS DISTINCT FROM 'SCANNED';
    IF v_valid_tier_count<>p_total_pages-v_scanned_count THEN RAISE EXCEPTION 'SwiftPress every tier-priced page result requires an active coverage tier for the analysis service' USING ERRCODE='22023'; END IF;

    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT p_analysis_id,parsed_result.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,COALESCE(parsed_result.has_graphic,false),parsed_result.black_coverage_pct,parsed_result.colored_coverage_pct,parsed_result.colored_pricing_coverage_pct,COALESCE(parsed_result.analysis_payload,'{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer,coverage_tier_id uuid,has_graphic boolean,black_coverage_pct numeric(5,2),colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb)
    LEFT JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    WHERE parsed_result.analysis_payload->>'page_classification'='SCANNED' OR tier_record.id IS NOT NULL
    ORDER BY parsed_result.page_number;
    GET DIAGNOSTICS v_inserted_page_count=ROW_COUNT;
    IF v_inserted_page_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress active coverage-tier configuration changed during page-result persistence' USING ERRCODE='55000'; END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record SET status='completed'::public.analysis_status,total_pages=p_total_pages,summary=p_summary,error_code=NULL,error_message=NULL,completed_at=pg_catalog.now() WHERE analysis_record.id=p_analysis_id AND analysis_record.status='processing'::public.analysis_status;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis state changed concurrently' USING ERRCODE='55000'; END IF;
  RETURN p_analysis_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.requeue_registered_customer_stale_colored_analyses(p_submission_id uuid)
RETURNS integer LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored re-analysis requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored re-analysis is unavailable' USING ERRCODE='P0002'; END IF;
  WITH stale AS (
    SELECT a.id FROM public.file_analyses AS a JOIN public.order_files AS f ON f.id=a.file_id
    WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL AND a.service_code='colored_print' AND a.status='completed'
      AND EXISTS(SELECT 1 FROM public.file_page_analyses AS p WHERE p.file_analysis_id=a.id AND (p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v4' OR p.colored_pricing_coverage_pct IS NULL))
  ), removed AS (DELETE FROM public.file_page_analyses AS p USING stale WHERE p.file_analysis_id=stale.id RETURNING p.file_analysis_id)
  UPDATE public.file_analyses AS a SET status='queued',engine_version=NULL,summary='{}'::jsonb,total_pages=NULL,started_at=NULL,completed_at=NULL,error_code=NULL,error_message=NULL WHERE a.id IN(SELECT id FROM stale);
  GET DIAGNOSTICS v_count=ROW_COUNT;
  RETURN v_count;
END;$function$;

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_colored_submission_production_counts(p_submission_id uuid)
RETURNS TABLE(source_pages integer,printable_pages integer,blank_pages integer,monochrome_pages integer,actual_color_pages integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
BEGIN
  RETURN QUERY WITH files AS(SELECT pg_catalog.count(*)::integer AS file_count,pg_catalog.sum(f.page_count)::integer AS source_count FROM public.order_files AS f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL), pages AS(SELECT pg_catalog.count(*)::integer AS page_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'<>'BLANK')::integer AS printable_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'='BLANK')::integer AS blank_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'='MONOCHROME')::integer AS mono_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification' IN('SCANNED','ACTUAL_COLOR'))::integer AS color_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification' NOT IN('BLANK','SCANNED','MONOCHROME','ACTUAL_COLOR') OR pg_catalog.jsonb_typeof(p.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean' OR (p.analysis_payload->>'page_classification'='BLANK') IS DISTINCT FROM (p.analysis_payload->>'is_blank'='true') OR p.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE p.analysis_payload->>'page_classification' WHEN 'BLANK' THEN 'blank' WHEN 'SCANNED' THEN 'scanned' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END OR p.black_coverage_pct IS NULL OR p.colored_coverage_pct IS NULL)::integer AS invalid_count FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id AND a.service_code='colored_print' AND a.status='completed' JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL)
  SELECT files.source_count,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.printable_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.blank_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.mono_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.color_count ELSE NULL END FROM files,pages;
END;$function$;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_colored_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_submission public.order_submissions%ROWTYPE; v_page record; v_rate record; v_base_tier text; v_visual_tier text; v_tier_label text; v_file_count integer; v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer; v_scanned integer; v_page_total numeric(12,2); v_finishing_total numeric(12,2); v_files jsonb; v_pages jsonb; v_finishing jsonb; v_provisional boolean:=false; v_stock_name text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored costing requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity<=0 OR (v_submission.colored_paper_stock IS NULL AND v_submission.paper_size NOT IN('short','a4','long')) OR (v_submission.colored_paper_stock IS NOT NULL AND v_submission.paper_size NOT IN('a4','a5')) THEN RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing' USING ERRCODE='P0002'; END IF;
  v_stock_name:=CASE v_submission.colored_paper_stock WHEN 'c2s_glossy_120' THEN 'C2S Glossy — 120 gsm' WHEN 'c2s_glossy_150' THEN 'C2S Glossy — 150 gsm' WHEN 'c2s_matte_150' THEN 'C2S Matte — 150 gsm' ELSE 'Standard Bond' END;
  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages,counts.monochrome_pages,counts.actual_color_pages INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;
  IF v_source IS NULL OR v_printable IS NULL OR v_printable=0 THEN RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content' USING ERRCODE='55000'; END IF;
  SELECT pg_catalog.count(*)::integer INTO v_scanned FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND p.analysis_payload->>'page_classification'='SCANNED';
  SELECT pg_catalog.count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'sha256_hex',f.sha256_hex,'canonical_sha256_hex',f.canonical_sha256_hex,'page_count',f.page_count,'analysis_id',a.id,'analysis_engine_version',a.engine_version,'analysis_completed_at',a.completed_at) ORDER BY f.file_sequence) INTO v_file_count,v_files FROM public.order_files AS f JOIN public.file_analyses AS a ON a.file_id=f.id AND a.service_code='colored_print' AND a.status='completed' AND a.total_pages=f.page_count WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL AND f.validation_status='valid' AND f.canonical_sha256_hex IS NOT NULL;
  IF v_file_count=0 OR v_file_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL) THEN RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete' USING ERRCODE='55000'; END IF;
  IF EXISTS(SELECT 1 FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND (p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v4' OR p.analysis_payload->>'page_classification' NOT IN('BLANK','SCANNED','MONOCHROME','ACTUAL_COLOR') OR p.colored_coverage_pct IS NULL OR p.colored_coverage_pct NOT BETWEEN 0 AND 100 OR p.colored_pricing_coverage_pct IS NULL OR p.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100 OR pg_catalog.jsonb_typeof(p.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR CASE WHEN pg_catalog.jsonb_typeof(p.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (p.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM p.colored_pricing_coverage_pct END OR p.analysis_payload->>'color_detection_state' NOT IN('NOT_DETECTED','DETECTED','UNCERTAIN') OR (p.analysis_payload->>'color_detection_state'='UNCERTAIN' AND p.analysis_payload->>'page_classification'<>'ACTUAL_COLOR') OR (p.analysis_payload->>'page_classification'='BLANK' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'true' OR p.colored_pricing_coverage_pct<>0)) OR (p.analysis_payload->>'page_classification'='SCANNED' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR p.analysis_payload->>'scan_state' IS DISTINCT FROM 'DETECTED' OR p.analysis_payload->>'pricing_override' IS DISTINCT FROM 'SCANNED_FIXED' OR p.analysis_payload->>'pricing_family' IS DISTINCT FROM 'scanned' OR p.coverage_tier_id IS NOT NULL)) OR (p.analysis_payload->>'page_classification'='MONOCHROME' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR p.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED' OR p.colored_pricing_coverage_pct<>0)) OR (p.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR p.analysis_payload->>'color_detection_state'='NOT_DETECTED' OR p.analysis_payload->>'visual_surcharge_tier' IS NOT NULL OR p.analysis_payload->>'logo_state' IS DISTINCT FROM 'NOT_DETECTED' OR p.analysis_payload->>'visual_only' IS DISTINCT FROM 'false')))) THEN RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent' USING ERRCODE='55000'; END IF;
  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  FOR v_page IN SELECT p.*,f.original_file_name,f.file_sequence FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id AND a.service_code='colored_print' JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id ORDER BY f.file_sequence,p.page_number LOOP
    IF v_page.analysis_payload->>'page_classification'='BLANK' THEN v_base_tier:='colored_blank'; v_tier_label:='Blank';
    ELSIF v_page.analysis_payload->>'page_classification'='SCANNED' THEN
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,pg_catalog.format('%s - Page %s - Scanned Page',v_page.original_file_name,v_page.page_number),v_submission.quantity,8.00,false,pg_catalog.jsonb_build_object('component','base','classification','SCANNED','pricing_family','scanned','pricing_override','SCANNED_FIXED','fixed_unit_amount',8.00,'colored_pricing_coverage_pct',v_page.colored_pricing_coverage_pct,'bw_surcharges_applied',false,'production_skipped',false));
      CONTINUE;
    ELSIF v_page.analysis_payload->>'page_classification'='MONOCHROME' THEN
      v_base_tier:=CASE WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=25 THEN 'bw_minimum' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=50 THEN 'bw_quarter' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=75 THEN 'bw_half' ELSE 'bw_whole' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable' USING ERRCODE='55000'; END IF;
      IF v_page.analysis_payload->>'visual_only'<>'true' THEN INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - Monochrome — B&W Pricing',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification','MONOCHROME','pricing_family','bw','bw_tier_code',v_base_tier)); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      IF v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN v_visual_tier:=CASE WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric>=50 THEN 'bw_visual_high' ELSE 'bw_visual_low' END; SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_visual_tier AND r.is_active AND t.is_active; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable' USING ERRCODE='55000'; END IF; INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W visual surcharge',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','visual_content','classification','MONOCHROME','bw_tier_code',v_visual_tier)); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      IF v_page.analysis_payload->>'logo_state'='DETECTED' THEN SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code='bw_logo' AND r.is_active AND t.is_active; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable' USING ERRCODE='55000'; END IF; INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W logo',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','logo','classification','MONOCHROME')); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      CONTINUE;
    ELSE
      v_base_tier:=CASE WHEN v_page.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN v_page.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN v_page.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END;
      v_tier_label:=CASE v_base_tier WHEN 'colored_minimum' THEN 'Minimum Color' WHEN 'colored_quarter' THEN 'Quarter Color' WHEN 'colored_medium' THEN 'Medium Color' ELSE 'Whole Color' END;
    END IF;
    SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='colored_print' AND r.paper_size=v_submission.paper_size AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
    IF NOT FOUND OR (v_base_tier='colored_blank' AND v_rate.amount<>0) THEN RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable' USING ERRCODE='55000'; END IF;
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,v_tier_label),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification',v_page.analysis_payload->>'page_classification','pricing_family',CASE WHEN v_base_tier='colored_blank' THEN 'blank' ELSE 'colored' END,'colored_tier_code',v_base_tier,'colored_pricing_coverage_pct',v_page.colored_pricing_coverage_pct,'bw_surcharges_applied',false,'production_skipped',v_base_tier='colored_blank')); v_provisional:=v_provisional OR v_rate.is_provisional;
  END LOOP;
  FOR v_rate IN SELECT item.*,r.id AS rate_id,r.amount,r.is_provisional FROM public.submission_finishing_items AS item JOIN public.finishing_rates AS r ON r.finishing_code=item.finishing_code AND r.is_active WHERE item.submission_id=p_submission_id ORDER BY item.id LOOP INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,finishing_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,v_rate.finishing_code::public.cost_item_type,'colored_print',v_rate.rate_id,CASE v_rate.finishing_code WHEN 'staple' THEN 'Staple' WHEN 'folder' THEN 'Folder' ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number) END,v_rate.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number)); v_provisional:=v_provisional OR v_rate.is_provisional; END LOOP;
  SELECT COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type='document_page'),0),COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type IN('staple','folder','lamination')),0) INTO v_page_total,v_finishing_total FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,'page_number',p.page_number,'tier_code',p.tier_code_snapshot,'tier_name',p.tier_name_snapshot,'black_coverage_pct',p.black_coverage_pct,'colored_coverage_pct',p.colored_coverage_pct,'colored_pricing_coverage_pct',p.colored_pricing_coverage_pct,'analysis_payload',p.analysis_payload) ORDER BY f.file_sequence,p.page_number) INTO v_pages FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id),'[]'::jsonb) INTO v_finishing FROM public.submission_finishing_items AS item WHERE item.submission_id=p_submission_id;
  UPDATE public.order_submissions SET total_pages=v_source,subtotal_amount=v_page_total,finishing_amount=v_finishing_total,addon_amount=0,total_amount=v_page_total+v_finishing_total,uses_provisional_configuration=v_provisional,calculation_snapshot=pg_catalog.jsonb_build_object('version',4,'calculated_at',pg_catalog.clock_timestamp(),'service_code','colored_print','algorithm_version','colored-printable-color-v4','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,'paper_stock',v_submission.colored_paper_stock,'paper_stock_display_name',v_stock_name,'copies',v_submission.quantity,'source_pages_per_copy',v_source,'printable_pages_per_copy',v_printable,'blank_pages_skipped_per_copy',v_blank,'monochrome_pages_per_copy',v_mono,'scanned_pages_per_copy',v_scanned,'actual_color_pages_per_copy',v_color-v_scanned,'files',v_files,'page_analyses',v_pages,'finishing_items',v_finishing,'subtotal_amount',v_page_total,'finishing_amount',v_finishing_total,'total_amount',v_page_total+v_finishing_total) WHERE id=p_submission_id;
  RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
END;$function$;

CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,p_amount_centavos bigint,p_paid_at timestamptz,p_event_id text,p_livemode boolean)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_payment public.payments%ROWTYPE; v_submission public.order_submissions%ROWTYPE; v_order_id uuid; v_order_reference text; v_queue_position integer; v_customer_name text; v_service_name text; v_printable integer;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501'; END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$' OR p_provider_payment_id!~'^pay_[A-Za-z0-9]+$' OR p_amount_centavos<=0 OR p_paid_at IS NULL OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id)='' THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_payment.status='successful' THEN SELECT id,order_reference INTO v_order_id,v_order_reference FROM public.orders WHERE id=v_payment.order_id; RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',true); END IF;
  IF v_payment.status<>'pending' OR v_payment.method<>'gcash_online' OR v_payment.provider<>'paymongo' OR v_payment.provider_reference<>p_checkout_session_id THEN RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=v_payment.submission_id FOR UPDATE;
  IF NOT FOUND OR v_submission.order_type<>'registered' OR v_submission.guest_session_id IS NOT NULL OR v_submission.service_code NOT IN('book_binding','bw_print','colored_print') OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<>v_payment.amount OR (v_submission.total_amount*100)::bigint<>p_amount_centavos OR v_submission.branch_id<>v_payment.branch_id OR v_submission.calculation_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text THEN RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment' USING ERRCODE='55000'; END IF;
  IF v_submission.service_code='colored_print' THEN SELECT counts.printable_pages INTO v_printable FROM public.swiftpress_colored_submission_production_counts(v_submission.id) AS counts; IF v_printable IS NULL OR v_printable<=0 OR v_submission.calculation_snapshot->>'service_code' IS DISTINCT FROM 'colored_print' OR v_submission.calculation_snapshot->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v4' OR v_submission.calculation_snapshot->>'paper_stock_display_name' IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid' USING ERRCODE='55000'; END IF; END IF;
  SELECT full_name INTO v_customer_name FROM public.profiles WHERE id=v_submission.customer_id AND role='customer' AND is_active; SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code; IF v_customer_name IS NULL OR v_service_name IS NULL THEN RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable' USING ERRCODE='55000'; END IF;
  v_order_id:=pg_catalog.gen_random_uuid(); v_order_reference:='ORD-'||pg_catalog.to_char(pg_catalog.clock_timestamp(),'YYYY')||'-'||pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(v_order_id::text,'-',''),1,8));
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at) VALUES(v_order_id,v_order_reference,v_submission.id,v_submission.branch_id,v_submission.customer_id,v_submission.service_code,'registered','confirmed','standard',v_submission.quantity,v_submission.paper_size,v_submission.total_pages,v_submission.total_amount,v_submission.uses_provisional_configuration,v_customer_name,v_service_name,v_submission.calculation_snapshot||pg_catalog.jsonb_build_object('cost_items',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id) FROM public.submission_cost_items AS item WHERE item.submission_id=v_submission.id)),p_paid_at,p_paid_at);
  UPDATE public.order_files SET order_id=v_order_id WHERE submission_id=v_submission.id AND deleted_at IS NULL AND order_id IS NULL; INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at) VALUES(v_order_id,NULL,'confirmed','payment_gateway','Authoritative PayMongo payment confirmation',p_paid_at); PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_submission.branch_id::text||':standard',0)); SELECT COALESCE(pg_catalog.max(position),0)+1 INTO v_queue_position FROM public.queue_entries WHERE branch_id=v_submission.branch_id AND queue_lane='standard' AND removed_at IS NULL; INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES(v_order_id,v_submission.branch_id,'standard',v_queue_position,p_paid_at); UPDATE public.payments SET status='successful',order_id=v_order_id,paid_at=p_paid_at,metadata=metadata||pg_catalog.jsonb_build_object('provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,'livemode',p_livemode,'verified_at',pg_catalog.clock_timestamp()) WHERE id=v_payment.id; UPDATE public.order_submissions SET status='converted' WHERE id=v_submission.id; INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_submission.customer_id,v_order_id,'confirmed','Order confirmed',pg_catalog.format('Your %s order has been paid and added to the Standard queue.',v_service_name),pg_catalog.jsonb_build_object('order_reference',v_order_reference)); PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',false);
END;$function$;

CREATE OR REPLACE FUNCTION public.release_colored_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint; v_rule record; v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp(); v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer; v_scanned integer; v_has_paper boolean:=false; v_has_black boolean:=false; v_has_color boolean:=false; v_has_finishing boolean:=false; v_paper_code text; v_stock_code text;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status='completed' AND v_order.service_code='colored_print' AND EXISTS(SELECT 1 FROM public.release_records WHERE order_id=p_order_id AND action_type='order_released') THEN RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','already_released',true); END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'colored_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Colored order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(v_order.submission_id); IF v_printable IS NULL OR v_printable<=0 OR v_source IS DISTINCT FROM v_order.total_pages THEN RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable' USING ERRCODE='55000'; END IF;
  SELECT pg_catalog.count(*)::integer INTO v_scanned FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.order_id=p_order_id AND p.analysis_payload->>'page_classification'='SCANNED';
  v_stock_code:=v_order.pricing_snapshot->>'paper_stock';
  v_paper_code:=CASE WHEN v_stock_code IS NULL AND v_order.paper_size='short' THEN 'short_bond_paper' WHEN v_stock_code IS NULL AND v_order.paper_size='a4' THEN 'a4_bond_paper' WHEN v_stock_code IS NULL AND v_order.paper_size='long' THEN 'long_bond_paper' WHEN v_stock_code='c2s_glossy_120' AND v_order.paper_size='a4' THEN 'a4_c2s_glossy_120_paper' WHEN v_stock_code='c2s_glossy_120' AND v_order.paper_size='a5' THEN 'a5_c2s_glossy_120_paper' WHEN v_stock_code='c2s_glossy_150' AND v_order.paper_size='a4' THEN 'a4_c2s_glossy_150_paper' WHEN v_stock_code='c2s_glossy_150' AND v_order.paper_size='a5' THEN 'a5_c2s_glossy_150_paper' WHEN v_stock_code='c2s_matte_150' AND v_order.paper_size='a4' THEN 'a4_c2s_matte_150_paper' WHEN v_stock_code='c2s_matte_150' AND v_order.paper_size='a5' THEN 'a5_c2s_matte_150_paper' ELSE NULL END;
  IF v_paper_code IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored paper stock snapshot is invalid' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE; IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at) VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','colored_print','source_pages',v_source,'printable_pages',v_printable,'blank_pages_skipped',v_blank,'monochrome_pages',v_mono,'scanned_pages',v_scanned,'actual_color_pages',v_color-v_scanned,'paper_stock',v_stock_code,'paper_inventory_code',v_paper_code),v_now) RETURNING id INTO v_release_id;
  FOR v_rule IN SELECT rule.*,item.code,item.category FROM public.inventory_usage_rules AS rule JOIN public.inventory_items AS item ON item.id=rule.inventory_item_id WHERE rule.service_code='colored_print' AND rule.is_active AND item.is_active AND (item.category<>'paper' OR item.code=v_paper_code) AND (rule.paper_size IS NULL OR rule.paper_size=v_order.paper_size) AND (rule.finishing_code IS NULL OR EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code=rule.finishing_code)) ORDER BY rule.inventory_item_id LOOP
    IF v_rule.code='black_toner_yield' THEN v_has_black:=true; SELECT pg_catalog.round(COALESCE(pg_catalog.sum(p.black_coverage_pct),0)/5.0*v_order.quantity,4) INTO v_required FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.order_id=p_order_id AND p.analysis_payload->>'page_classification' IN('MONOCHROME','SCANNED');
    ELSIF v_rule.code='colored_toner_yield' THEN v_has_color:=true; SELECT pg_catalog.round(COALESCE(pg_catalog.sum(p.colored_coverage_pct),0)/5.0*v_order.quantity,4) INTO v_required FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.order_id=p_order_id AND p.analysis_payload->>'page_classification' IN('SCANNED','ACTUAL_COLOR');
    ELSIF v_rule.finishing_code='staple' THEN v_has_finishing:=true; v_required:=v_order.quantity*v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code='lamination' THEN v_has_finishing:=true; SELECT COALESCE(pg_catalog.sum(quantity),0)*v_rule.quantity_per_unit INTO v_required FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code='lamination';
    ELSIF v_rule.consumption_basis='per_printed_page' AND v_rule.code=v_paper_code THEN v_has_paper:=true; v_required:=v_printable*v_order.quantity*v_rule.quantity_per_unit;
    ELSE RAISE EXCEPTION 'SwiftPress Colored inventory rule is unsupported' USING ERRCODE='55000'; END IF;
    IF v_required IS NULL OR v_required<0 THEN RAISE EXCEPTION 'SwiftPress Colored inventory requirement is invalid' USING ERRCODE='55000'; END IF; IF v_required=0 THEN CONTINUE; END IF;
    SELECT quantity_on_hand INTO v_before FROM public.branch_inventory WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id FOR UPDATE; IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_rule.code USING ERRCODE='23514'; END IF;
    v_after:=v_before-v_required; UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id;
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata) VALUES(v_order.branch_id,v_rule.inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_rule.inventory_item_id::text,'Colored Print order release',pg_catalog.jsonb_build_object('usage_rule_id',v_rule.id,'is_provisional',v_rule.is_provisional,'source_pages',v_source,'printable_pages',v_printable,'blank_pages_skipped',v_blank,'paper_stock',v_stock_code));
  END LOOP;
  IF NOT v_has_paper OR NOT v_has_black OR NOT v_has_color OR (EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code IN('staple','lamination')) AND NOT v_has_finishing) THEN RAISE EXCEPTION 'SwiftPress Colored inventory configuration is unavailable' USING ERRCODE='55000'; END IF;
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id; UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active'; INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now); UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL; INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Colored Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id,'already_released',false);
END;$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMENT ON COLUMN public.file_page_analyses.colored_pricing_coverage_pct IS
  'Client-authoritative v4 rendered Color Coverage; SCANNED pages retain measured evidence but use the separate fixed scanned-page pricing override.';

COMMIT;
