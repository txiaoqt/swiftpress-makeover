-- SP-STAB-01 FIX 03: reuse transaction-local, already validated analysis evidence.
-- Parent FOR UPDATE locks, original pre-validation, finishing guards and costing stay intact.
-- Page/file mutations acquire that same parent lock; no caller-supplied cache is trusted.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE stab03_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata,md5(prosrc) body_md5 FROM pg_proc p;
CREATE TEMP TABLE stab03_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE stab03_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_customer_configuration_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure AND md5(replace(prosrc,E'\r\n',E'\n'))='68a1cb33f1362831ac5fe45072baf5b8' AND proowner='swiftpress_customer_configuration_owner'::regrole AND prosecdef AND provolatile='v' AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog'])
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure AND md5(replace(prosrc,E'\r\n',E'\n'))='b7a95cd3811ff787b1db3cb024aa036f' AND proowner='swiftpress_customer_configuration_owner'::regrole AND prosecdef AND provolatile='v' AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog'])
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure AND md5(replace(prosrc,E'\r\n',E'\n'))='8f3b9dbf20aed6a1e3b0df020783fccf' AND proowner='swiftpress_customer_configuration_owner'::regrole AND prosecdef AND provolatile='v' AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog']) THEN
 RAISE EXCEPTION 'SP-STAB-01 configuration predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $replace_0$ DECLARE definition text; old_body text; BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,old_body FROM pg_proc WHERE oid='public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure;
 EXECUTE replace(definition,old_body,$body_0$
DECLARE
  v_result jsonb;
  v_submission_id uuid;
  v_target_count integer;
  v_target_distinct_count integer;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
     OR p_quantity IS NULL OR p_quantity <= 0
     OR p_finishing_code IS NULL
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
     OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
     OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;

  SELECT submission_record.id INTO v_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id
    AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.order_type='registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code='bw_print' AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'bw_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis results are inconsistent' USING ERRCODE='55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_file_result)) <> 5
       OR NOT (v_file_result ? 'file_id' AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name' AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis')
       OR v_file_result ->> 'validation_status' <> 'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <> 'object' THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_analysis_result)) <> 3
       OR NOT (v_analysis_result ? 'status' AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages')
       OR v_analysis_result ->> 'status' <> 'completed'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'total_pages') <> 'number'
       OR v_analysis_result ->> 'total_pages' !~ '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'pages') <> 'array'
       OR pg_catalog.jsonb_array_length(v_analysis_result -> 'pages') <>
         (v_analysis_result ->> 'total_pages')::integer
       OR NOT EXISTS (
         SELECT 1
         FROM public.order_files AS file_record
         WHERE file_record.id = (v_file_result ->> 'file_id')::uuid
           AND file_record.submission_id = v_submission_id
           AND file_record.deleted_at IS NULL
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
       ) THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_target_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
        AS target(file_id uuid, page_number integer, quantity integer)
      LEFT JOIN public.order_files AS file_record
        ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL
      WHERE file_record.id IS NULL OR target.page_number IS NULL OR target.page_number<1
        OR target.page_number>file_record.page_count OR target.quantity IS NULL
        OR target.quantity<1 OR target.quantity>p_quantity
    ) OR v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets)
      OR v_target_distinct_count<>v_target_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
    SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid,page_number integer,quantity integer);
  END IF;

  UPDATE public.order_submissions SET paper_size=p_paper_size, quantity=p_quantity
  WHERE id=v_submission_id;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'finishing_code', finishing_record.finishing_code,
        'quantity', finishing_record.quantity,
        'target_file_id', finishing_record.target_file_id,
        'target_page_number', finishing_record.target_page_number
      ) ORDER BY finishing_record.finishing_code, finishing_record.target_file_id, finishing_record.target_page_number)
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code = 'bw_print' AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  SELECT v_result || pg_catalog.jsonb_build_object(
    'files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', file_record.value -> 'file_id',
      'file_sequence', file_record.value -> 'file_sequence',
      'original_file_name', file_record.value -> 'original_file_name',
      'page_count', file_record.value -> 'analysis' -> 'total_pages'
    ) ORDER BY (file_record.value ->> 'file_sequence')::integer)
  )
  INTO v_result
  FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value);

  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));

END;
$body_0$);
END $replace_0$;
DO $replace_1$ DECLARE definition text; old_body text; BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,old_body FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure;
 EXECUTE replace(definition,old_body,$body_1$
DECLARE v_result jsonb; v_prechecked jsonb; v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' OR (p_paper_stock IS NULL AND p_paper_size NOT IN('short','a4','long')) OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN('a4','a5')) THEN RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  v_prechecked:=public.get_registered_customer_colored_print_configuration(v_submission_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT(target.file_id,target.page_number)) INTO v_target_count,v_distinct_count FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer);
    IF v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct_count<>v_target_count OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer) LEFT JOIN public.order_files AS f ON f.id=target.file_id AND f.submission_id=v_submission_id AND f.deleted_at IS NULL LEFT JOIN public.file_analyses AS a ON a.file_id=f.id AND a.service_code='colored_print' AND a.status='completed' LEFT JOIN public.file_page_analyses AS p ON p.file_analysis_id=a.id AND p.page_number=target.page_number WHERE f.id IS NULL OR p.id IS NULL OR p.analysis_payload->>'is_blank'<>'false' OR target.quantity IS NULL OR target.quantity<1 OR target.quantity>p_quantity) THEN RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages' USING ERRCODE='22023'; END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer); END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,colored_paper_stock=p_paper_stock,quantity=p_quantity WHERE id=v_submission_id;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'paper_stock',s.colored_paper_stock,'quantity',s.quantity,'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.id) FROM public.submission_finishing_items AS i WHERE i.submission_id=s.id),'[]'::jsonb)) INTO v_result FROM public.order_submissions AS s WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL AND s.service_code='colored_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result || pg_catalog.jsonb_build_object('files',v_prechecked->'files','finishing_availability',public.swiftpress_finishing_availability(p_submission_id));

END;$body_1$);
END $replace_1$;
DO $replace_2$ DECLARE definition text; old_body text; BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,old_body FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure;
 EXECUTE replace(definition,old_body,$body_2$
DECLARE v_result jsonb; v_prechecked jsonb; v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN('short','a4','long') OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN RAISE EXCEPTION 'SwiftPress Colored configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  v_prechecked:=public.get_registered_customer_colored_print_configuration(v_submission_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT(target.file_id,target.page_number)) INTO v_target_count,v_distinct_count FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer);
    IF v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct_count<>v_target_count OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer) LEFT JOIN public.order_files AS file_record ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='colored_print' AND analysis_record.status='completed' LEFT JOIN public.file_page_analyses AS page_record ON page_record.file_analysis_id=analysis_record.id AND page_record.page_number=target.page_number WHERE file_record.id IS NULL OR page_record.id IS NULL OR page_record.analysis_payload->>'is_blank'<>'false' OR target.quantity IS NULL OR target.quantity<1 OR target.quantity>p_quantity) THEN RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages' USING ERRCODE='22023'; END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer); END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity WHERE id=v_submission_id;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'paper_stock',s.colored_paper_stock,'quantity',s.quantity,'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.id) FROM public.submission_finishing_items AS i WHERE i.submission_id=s.id),'[]'::jsonb)) INTO v_result FROM public.order_submissions AS s WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL AND s.service_code='colored_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result || pg_catalog.jsonb_build_object('files',v_prechecked->'files','finishing_availability',public.swiftpress_finishing_availability(p_submission_id));

END;$body_2$);
END $replace_2$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p EXCEPT SELECT oid,metadata FROM stab03_functions) UNION ALL (SELECT oid,metadata FROM stab03_functions EXCEPT SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p))
 OR EXISTS(SELECT 1 FROM pg_proc p JOIN stab03_functions s USING(oid) WHERE p.oid NOT IN('public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure,'public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure,'public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure) AND md5(p.prosrc)<>s.body_md5)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM stab03_members) UNION ALL (SELECT * FROM stab03_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM stab03_schemas) UNION ALL (SELECT * FROM stab03_schemas EXCEPT SELECT oid,nspacl FROM pg_namespace)) THEN
 RAISE EXCEPTION 'SP-STAB-01 configuration metadata/authority changed' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
