-- SP-STAB-01 FIX 02: one authorized file/page traversal for integrity and JSON.
-- Local review only. No RLS, grants, signatures, output fields or controls change.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE stab02_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata,md5(prosrc) body_md5 FROM pg_proc p;
CREATE TEMP TABLE stab02_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE stab02_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_registered_customer_file_analysis_results(uuid)'::regprocedure
  AND md5(replace(prosrc,E'\r\n',E'\n'))='b26d82852de97ccfeb6a466507b42ad0'
  AND proowner='swiftpress_function_owner'::regrole AND prosecdef AND provolatile='s' AND prorettype='jsonb'::regtype
  AND proconfig=ARRAY['search_path=pg_catalog'])
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION 'SP-STAB-01 reader predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
DO $replace$ DECLARE definition text; body text; BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,body FROM pg_proc WHERE oid='public.get_registered_customer_file_analysis_results(uuid)'::regprocedure;
 EXECUTE replace(definition,body,$corrected$
DECLARE
  v_service_code text;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamptz;
  v_configuration_locked_at timestamptz;
  v_files jsonb;
  v_inconsistent boolean;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer'::public.user_role THEN
    RAISE EXCEPTION 'SwiftPress AFA result read requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress submission identifier must not be NULL' USING ERRCODE='22004';
  END IF;
  SELECT submission_record.service_code,submission_record.status,submission_record.branch_locked_at,submission_record.configuration_locked_at
  INTO v_service_code,v_submission_status,v_branch_locked_at,v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Registered-Customer AFA results are unavailable' USING ERRCODE='P0002';
  END IF;
  IF v_submission_status IS DISTINCT FROM 'draft'::public.submission_status
     OR v_branch_locked_at IS NULL
     OR v_configuration_locked_at IS NOT NULL
     OR v_service_code NOT IN('bw_print','colored_print','book_binding') THEN
    RAISE EXCEPTION 'SwiftPress Registered-Customer AFA results are unavailable' USING ERRCODE='P0002';
  END IF;
  SELECT COALESCE(pg_catalog.bool_or(analysis_record.id IS NOT NULL AND (
      analysis_record.service_code<>v_service_code
      OR file_record.validation_status IS DISTINCT FROM 'valid'::public.file_validation_status
      OR (analysis_record.status='completed'::public.analysis_status AND analysis_record.total_pages IS NULL)
      OR (analysis_record.status<>'completed'::public.analysis_status AND analysis_record.total_pages IS NOT NULL)
      OR (analysis_record.service_code='book_binding' AND page_set.page_count>0)
      OR (analysis_record.status<>'completed'::public.analysis_status AND page_set.page_count>0)
      OR (analysis_record.status='completed'::public.analysis_status AND analysis_record.service_code IN('bw_print','colored_print')
          AND (page_set.page_count<>analysis_record.total_pages OR page_set.first_page<>1 OR page_set.last_page<>analysis_record.total_pages))
    )),false),
    COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id',file_record.id,'file_sequence',file_record.file_sequence,
      'original_file_name',file_record.original_file_name,'validation_status',file_record.validation_status,
      'analysis',CASE WHEN analysis_record.id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
        'status',analysis_record.status,'total_pages',analysis_record.total_pages,
        'pages',CASE WHEN analysis_record.service_code='book_binding' THEN '[]'::jsonb ELSE COALESCE(page_set.pages,'[]'::jsonb) END) END
    ) ORDER BY file_record.file_sequence),'[]'::jsonb)
  INTO v_inconsistent,v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id
  LEFT JOIN LATERAL (
    SELECT pg_catalog.count(*) AS page_count,pg_catalog.min(page_record.page_number) AS first_page,
      pg_catalog.max(page_record.page_number) AS last_page,
      pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'page_number',page_record.page_number,'tier_code_snapshot',page_record.tier_code_snapshot,
        'tier_name_snapshot',page_record.tier_name_snapshot,'has_graphic',page_record.has_graphic,
        'black_coverage_pct',page_record.black_coverage_pct,
        'colored_coverage_pct',CASE WHEN analysis_record.service_code='colored_print'
          THEN COALESCE(page_record.colored_pricing_coverage_pct,page_record.colored_coverage_pct)
          ELSE page_record.colored_coverage_pct END
      ) ORDER BY page_record.page_number) AS pages
    FROM public.file_page_analyses AS page_record
    WHERE page_record.file_analysis_id=analysis_record.id
  ) AS page_set ON true
  WHERE file_record.submission_id=p_submission_id AND file_record.deleted_at IS NULL;
  IF v_inconsistent THEN
    RAISE EXCEPTION 'SwiftPress persisted AFA results are inconsistent' USING ERRCODE='55000';
  END IF;
  RETURN pg_catalog.jsonb_build_object('submission_id',p_submission_id,'service_code',v_service_code,'files',v_files);
END;$corrected$);
END $replace$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p EXCEPT SELECT oid,metadata FROM stab02_functions)
 UNION ALL (SELECT oid,metadata FROM stab02_functions EXCEPT SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p))
 OR EXISTS(SELECT 1 FROM pg_proc p JOIN stab02_functions s USING(oid) WHERE p.oid<>'public.get_registered_customer_file_analysis_results(uuid)'::regprocedure AND md5(p.prosrc)<>s.body_md5)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM stab02_members) UNION ALL (SELECT * FROM stab02_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM stab02_schemas) UNION ALL (SELECT * FROM stab02_schemas EXCEPT SELECT oid,nspacl FROM pg_namespace)) THEN
  RAISE EXCEPTION 'SP-STAB-01 reader metadata/authority changed' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
