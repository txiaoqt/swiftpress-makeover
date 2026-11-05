-- SP-STAB-01 FIX04: reduce measured repeated planning during atomic page persistence.
-- No guard/trigger/query predicate/lock is removed; no authorization result is cached.
-- plan_cache_mode is scoped to the existing INSERT and restored on success/error.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE fix04_plan_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata,md5(prosrc) body_md5 FROM pg_proc p;
CREATE TEMP TABLE fix04_plan_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE fix04_plan_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE fix04_plan_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE fix04_plan_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure AND md5(replace(prosrc,E'\r\n',E'\n'))='9b3e903245e5907d85658af3c4f6fc22' AND proowner='swiftpress_file_analysis_owner'::regrole AND prosecdef AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog'])
 THEN RAISE EXCEPTION 'SP-STAB-01 completion plan predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $replace$ DECLARE definition text; old_body text; BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,old_body FROM pg_proc WHERE oid='public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure;
 EXECUTE replace(definition,old_body,$corrected$
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_inserted_page_count bigint;
  v_previous_plan_cache_mode text;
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

    -- Reuse query plans only; all RLS/security predicates still execute normally.
    v_previous_plan_cache_mode:=pg_catalog.current_setting('plan_cache_mode');
    BEGIN
      PERFORM pg_catalog.set_config('plan_cache_mode','force_generic_plan',true);
    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT p_analysis_id,parsed_result.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,COALESCE(parsed_result.has_graphic,false),parsed_result.black_coverage_pct,parsed_result.colored_coverage_pct,parsed_result.colored_pricing_coverage_pct,COALESCE(parsed_result.analysis_payload,'{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer,coverage_tier_id uuid,has_graphic boolean,black_coverage_pct numeric(5,2),colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    ORDER BY parsed_result.page_number;
    GET DIAGNOSTICS v_inserted_page_count=ROW_COUNT;
      PERFORM pg_catalog.set_config('plan_cache_mode',v_previous_plan_cache_mode,true);
    EXCEPTION WHEN OTHERS THEN
      -- The subtransaction also restores the local setting on query cancellation.
      PERFORM pg_catalog.set_config('plan_cache_mode',v_previous_plan_cache_mode,true);
      RAISE;
    END;
    IF v_inserted_page_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress active coverage-tier configuration changed during page-result persistence' USING ERRCODE='55000'; END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record SET status='completed'::public.analysis_status,total_pages=p_total_pages,summary=p_summary,error_code=NULL,error_message=NULL,completed_at=pg_catalog.now() WHERE analysis_record.id=p_analysis_id AND analysis_record.status='processing'::public.analysis_status;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis state changed concurrently' USING ERRCODE='55000'; END IF;
  RETURN p_analysis_id;
END;
$corrected$);
END $replace$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p EXCEPT SELECT oid,metadata FROM fix04_plan_functions) UNION ALL (SELECT oid,metadata FROM fix04_plan_functions EXCEPT SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p))
 OR EXISTS(SELECT 1 FROM pg_proc p JOIN fix04_plan_functions b USING(oid) WHERE p.oid<>'public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)'::regprocedure AND md5(p.prosrc)<>b.body_md5)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM fix04_plan_members) UNION ALL (SELECT * FROM fix04_plan_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM fix04_plan_schemas) UNION ALL (SELECT * FROM fix04_plan_schemas EXCEPT SELECT oid,nspacl FROM pg_namespace))
 OR EXISTS((SELECT oid,to_jsonb(p) FROM pg_policy p EXCEPT SELECT * FROM fix04_plan_policies) UNION ALL (SELECT * FROM fix04_plan_policies EXCEPT SELECT oid,to_jsonb(p) FROM pg_policy p))
 OR EXISTS((SELECT oid,to_jsonb(t) FROM pg_trigger t EXCEPT SELECT * FROM fix04_plan_triggers) UNION ALL (SELECT * FROM fix04_plan_triggers EXCEPT SELECT oid,to_jsonb(t) FROM pg_trigger t))
 THEN RAISE EXCEPTION 'SP-STAB-01 completion plan metadata/authority changed' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
