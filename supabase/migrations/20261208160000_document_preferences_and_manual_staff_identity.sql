-- Human-approved staff identity and analysis-independent document preferences.
-- Existing cost, lock, analysis, payment and historical finishing contracts are preserved.
BEGIN;

SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';

CREATE TEMP TABLE preferences_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;

CREATE TEMP TABLE preferences_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' AS value FROM pg_proc p;

DO $g$ BEGIN IF has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_customer_configuration_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer membership'; END IF; END $g$;

GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;

GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;

DO $g$ BEGIN IF has_schema_privilege('swiftpress_function_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer membership'; END IF; END $g$;

GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;

DO $g$ BEGIN IF has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer membership'; END IF; END $g$;

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

CREATE POLICY order_files_book_preferences_owner_select ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner USING (storage_scope='registered' AND deleted_at IS NULL AND EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.service_code='book_binding' AND s.order_type='registered' AND s.guest_session_id IS NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL));

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure) IS DISTINCT FROM '3f56906e9223ce8ea830bbec95386314' THEN RAISE EXCEPTION 'Preferences read baseline differs: get_registered_customer_book_binding_configuration'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_book_binding_preferences(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_configuration jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'book_title_line_count', submission_record.book_title_line_count,
    'book_name_count', submission_record.book_name_count
  )
  INTO v_configuration
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF v_configuration IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
  RETURN v_configuration;
END;
$function$
;

ALTER FUNCTION public.get_registered_customer_book_binding_preferences(p_submission_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.get_registered_customer_book_binding_preferences(p_submission_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_book_binding_preferences(p_submission_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_book_binding_preferences(p_submission_id uuid) TO authenticated;

RESET ROLE;

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.get_registered_customer_bw_print_configuration(uuid)'::regprocedure) IS DISTINCT FROM '7b9bd5113841165f6aa25490545d1492' THEN RAISE EXCEPTION 'Preferences read baseline differs: get_registered_customer_bw_print_configuration'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_bw_print_preferences(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;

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

IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
SELECT v_result || pg_catalog.jsonb_build_object('files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence)) INTO v_result FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;
$function$
;

ALTER FUNCTION public.get_registered_customer_bw_print_preferences(p_submission_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.get_registered_customer_bw_print_preferences(p_submission_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_bw_print_preferences(p_submission_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_bw_print_preferences(p_submission_id uuid) TO authenticated;

RESET ROLE;

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.get_registered_customer_colored_print_configuration(uuid)'::regprocedure) IS DISTINCT FROM '801c337d4faa54f532339741ae8cd042' THEN RAISE EXCEPTION 'Preferences read baseline differs: get_registered_customer_colored_print_configuration'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_colored_print_preferences(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb; v_afa_results jsonb; v_file_result jsonb; v_analysis_result jsonb; v_file_count integer:=0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'paper_stock',s.colored_paper_stock,'quantity',s.quantity,'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.id) FROM public.submission_finishing_items AS i WHERE i.submission_id=s.id),'[]'::jsonb)) INTO v_result FROM public.order_submissions AS s WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL AND s.service_code='colored_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
SELECT v_result || pg_catalog.jsonb_build_object('files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence)) INTO v_result FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;$function$
;

ALTER FUNCTION public.get_registered_customer_colored_print_preferences(p_submission_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.get_registered_customer_colored_print_preferences(p_submission_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_colored_print_preferences(p_submission_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_colored_print_preferences(p_submission_id uuid) TO authenticated;

RESET ROLE;

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.book_binding_configuration_engine(uuid, uuid, uuid)'::regprocedure) IS DISTINCT FROM 'acb1a3b88a69af59185c886af720435d' THEN RAISE EXCEPTION 'Preferences read baseline differs: book_binding_configuration_engine'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.book_binding_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid DEFAULT NULL::uuid, p_guest_session_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission_id uuid;
  v_paper_size public.paper_size;
  v_quantity integer;
  v_book_title_line_count smallint;
  v_book_name_count smallint;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL
     OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    submission_record.id,
    submission_record.paper_size,
    submission_record.quantity,
    submission_record.book_title_line_count,
    submission_record.book_name_count
  INTO
    v_submission_id,
    v_paper_size,
    v_quantity,
    v_book_title_line_count,
    v_book_name_count
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND (submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))
    AND (submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
    AND submission_record.branch_id = p_guest_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;


IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object(
    'submission_id', v_submission_id,
    'service_code', 'book_binding',
    'paper_size', v_paper_size,
    'quantity', v_quantity,
    'book_title_line_count', v_book_title_line_count,
    'book_name_count', v_book_name_count
  );
END;
$function$
;

ALTER FUNCTION public.book_binding_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.book_binding_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.book_binding_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

RESET ROLE;

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.get_bw_print_configuration_engine(uuid, uuid, uuid)'::regprocedure) IS DISTINCT FROM '438d7cc8895fbc5e6cb35a1ebf2041ca' THEN RAISE EXCEPTION 'Preferences read baseline differs: get_bw_print_configuration_engine'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.get_bw_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;v_files integer;v_ready integer;
BEGIN
 IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) THEN RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'quantity',s.quantity,
  'finishing_items',COALESCE((SELECT jsonb_agg(jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.finishing_code,i.target_file_id,i.target_page_number) FROM public.submission_finishing_items i WHERE i.submission_id=s.id),'[]'::jsonb),
  'files',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
 INTO v_result FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.order_type='walk_in' AND s.customer_id IS NULL AND (s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))) AND (s.expires_at>clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
 AND s.branch_id=p_guest_branch_id;
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002';END IF;
IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
 RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END $function$
;

ALTER FUNCTION public.get_bw_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.get_bw_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_bw_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

RESET ROLE;

DO $baseline$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.get_colored_print_configuration_engine(uuid, uuid, uuid)'::regprocedure) IS DISTINCT FROM '21d1dd0e0bccf0482ee24e46caa10dfa' THEN RAISE EXCEPTION 'Preferences read baseline differs: get_colored_print_configuration_engine'; END IF; END $baseline$;

CREATE OR REPLACE FUNCTION public.get_colored_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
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
     OR p_guest_branch_id IS NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) THEN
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
    AND (submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))
    AND submission_record.branch_id = p_guest_branch_id
    AND (submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id));

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;
IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
 RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;
$function$
;

ALTER FUNCTION public.get_colored_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) OWNER TO swiftpress_customer_configuration_owner;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION public.get_colored_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_colored_print_preferences_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid) TO swiftpress_function_owner,swiftpress_registered_order_owner;

RESET ROLE;

CREATE FUNCTION public.get_guest_bw_print_preferences(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid; BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_bw_print_preferences_engine(p_submission_id,b,p_session_id);END $f$;

ALTER FUNCTION public.get_guest_bw_print_preferences(uuid,text,uuid) OWNER TO swiftpress_function_owner;

SET LOCAL ROLE swiftpress_function_owner;

REVOKE ALL ON FUNCTION public.get_guest_bw_print_preferences(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_guest_bw_print_preferences(uuid,text,uuid) TO service_role;

RESET ROLE;

CREATE FUNCTION public.get_guest_colored_print_preferences(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid; BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_colored_print_preferences_engine(p_submission_id,b,p_session_id);END $f$;

ALTER FUNCTION public.get_guest_colored_print_preferences(uuid,text,uuid) OWNER TO swiftpress_function_owner;

SET LOCAL ROLE swiftpress_function_owner;

REVOKE ALL ON FUNCTION public.get_guest_colored_print_preferences(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_guest_colored_print_preferences(uuid,text,uuid) TO service_role;

RESET ROLE;

CREATE FUNCTION public.get_guest_book_binding_preferences(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid; BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.book_binding_preferences_engine(p_submission_id,b,p_session_id);END $f$;

ALTER FUNCTION public.get_guest_book_binding_preferences(uuid,text,uuid) OWNER TO swiftpress_function_owner;

SET LOCAL ROLE swiftpress_function_owner;

REVOKE ALL ON FUNCTION public.get_guest_book_binding_preferences(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_guest_book_binding_preferences(uuid,text,uuid) TO service_role;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_registered_customer_book_binding_configuration(uuid, paper_size, integer, smallint, smallint)'::regprocedure) IS DISTINCT FROM '7e84dec6f673da35174104ccccbb7e10' THEN RAISE EXCEPTION 'Preferences baseline differs: set_registered_customer_book_binding_configuration'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_registered_customer_book_binding_configuration(p_submission_id uuid, p_paper_size paper_size, p_quantity integer, p_book_title_line_count smallint, p_book_name_count smallint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_customer_id uuid;
  v_locked_submission_id uuid;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
  v_configuration jsonb;
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_paper_size IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding paper size must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding quantity must be positive'
      USING ERRCODE = '22023';
  END IF;

  IF p_book_title_line_count IS NULL
     OR p_book_title_line_count < 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding title-line count must be zero or positive'
      USING ERRCODE = '22023';
  END IF;

  IF p_book_name_count IS NULL
     OR p_book_name_count < 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding name count must be zero or positive'
      USING ERRCODE = '22023';
  END IF;

  -- Serialize against the authoritative submission row before
  -- checking AFA readiness and applying the guarded mutation.
  SELECT submission_record.id
  INTO v_locked_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
  UPDATE public.order_submissions AS submission_record
  SET
    paper_size = p_paper_size,
    quantity = p_quantity,
    book_title_line_count = p_book_title_line_count,
    book_name_count = p_book_name_count
  WHERE submission_record.id = v_locked_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  RETURNING pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'book_title_line_count', submission_record.book_title_line_count,
    'book_name_count', submission_record.book_name_count
  )
  INTO v_configuration;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration changed concurrently and is unavailable'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_configuration;
END;
$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_registered_customer_bw_print_configuration(uuid, paper_size, integer, text, integer, jsonb)'::regprocedure) IS DISTINCT FROM '6b99377ece28f3c6aa247751ec0ed47b' THEN RAISE EXCEPTION 'Preferences baseline differs: set_registered_customer_bw_print_configuration'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_registered_customer_bw_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 IF p_finishing_code IS NULL OR p_finishing_code='lamination' THEN RAISE EXCEPTION 'Lamination is no longer available for new selections' USING ERRCODE='22023'; END IF;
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

IF NOT EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL) OR EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND (f.order_id IS NOT NULL OR f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS NULL OR f.page_count<=0)) THEN RAISE EXCEPTION 'Validated document files are required' USING ERRCODE='55000'; END IF;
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

SELECT v_result || pg_catalog.jsonb_build_object('files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence)) INTO v_result FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));

END;
$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid, paper_size, colored_paper_stock, integer, text, integer, jsonb)'::regprocedure) IS DISTINCT FROM '2f276dab7cfbef644c35d21477adb5f6' THEN RAISE EXCEPTION 'Preferences baseline differs: set_registered_customer_colored_print_configuration'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_registered_customer_colored_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_paper_stock colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb; v_prechecked jsonb; v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
 IF p_finishing_code IS NULL OR p_finishing_code='lamination' THEN RAISE EXCEPTION 'Lamination is no longer available for new selections' USING ERRCODE='22023'; END IF;
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' OR (p_paper_stock IS NULL AND p_paper_size NOT IN('short','a4','long')) OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN('a4','a5')) THEN RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  v_prechecked:=public.get_registered_customer_colored_print_preferences(v_submission_id);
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

END;$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_book_binding_configuration_engine(uuid, uuid, uuid, paper_size, integer, smallint, smallint)'::regprocedure) IS DISTINCT FROM '4b279657b286d473c69c01084e662773' THEN RAISE EXCEPTION 'Preferences baseline differs: set_book_binding_configuration_engine'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_book_binding_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_quantity integer, p_book_title_line_count smallint, p_book_name_count smallint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_id uuid;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
     OR p_paper_size IS NULL OR p_quantity IS NULL OR p_quantity<=0
     OR p_book_title_line_count IS NULL OR p_book_title_line_count<0
     OR p_book_name_count IS NULL OR p_book_name_count<0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.id INTO v_id FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='book_binding' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND (s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))) AND (s.expires_at>clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
    AND s.branch_id=p_guest_branch_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.book_binding_preferences_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity,
    book_title_line_count=p_book_title_line_count,book_name_count=p_book_name_count
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding configuration changed concurrently and is unavailable' USING ERRCODE='55000'; END IF;
  RETURN public.book_binding_preferences_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END $function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_colored_print_configuration_engine(uuid, uuid, uuid, paper_size, colored_paper_stock, integer, text, integer, jsonb)'::regprocedure) IS DISTINCT FROM '3359a4feb865bd05a646f9e027451f43' THEN RAISE EXCEPTION 'Preferences baseline differs: set_colored_print_configuration_engine'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_paper_stock colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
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
 IF p_finishing_code IS NULL OR p_finishing_code='lamination' THEN RAISE EXCEPTION 'Lamination is no longer available for new selections' USING ERRCODE='22023'; END IF;
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) THEN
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
    AND (submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))
    AND submission_record.branch_id = p_guest_branch_id
    AND (submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.get_colored_print_preferences_engine(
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

  RETURN public.get_colored_print_preferences_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );
END;
$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_registered_customer_colored_print_configuration(uuid, paper_size, integer, text, integer, jsonb)'::regprocedure) IS DISTINCT FROM 'b2ceb33132adcfe4f90badbec7f24687' THEN RAISE EXCEPTION 'Preferences baseline differs: set_registered_customer_colored_print_configuration'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_registered_customer_colored_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb; v_prechecked jsonb; v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
 IF p_finishing_code IS NULL OR p_finishing_code='lamination' THEN RAISE EXCEPTION 'Lamination is no longer available for new selections' USING ERRCODE='22023'; END IF;
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN('short','a4','long') OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN RAISE EXCEPTION 'SwiftPress Colored configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  v_prechecked:=public.get_registered_customer_colored_print_preferences(v_submission_id);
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

END;$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.set_bw_print_configuration_engine(uuid, uuid, uuid, paper_size, integer, text, integer, jsonb)'::regprocedure) IS DISTINCT FROM '8ad66a247c83b144e5ff744f3e47f218' THEN RAISE EXCEPTION 'Preferences baseline differs: set_bw_print_configuration_engine'; END IF; END $check$;

SET LOCAL ROLE swiftpress_customer_configuration_owner;

CREATE OR REPLACE FUNCTION public.set_bw_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_id uuid; v_count integer; v_distinct integer;
BEGIN
 IF p_finishing_code IS NULL OR p_finishing_code='lamination' THEN RAISE EXCEPTION 'Lamination is no longer available for new selections' USING ERRCODE='22023'; END IF;
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
    OR p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
    OR p_quantity IS NULL OR p_quantity<=0
    OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
    OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0))
    OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
    OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
    OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.id INTO v_id FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND (s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))) AND (s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))
    AND s.branch_id=p_guest_branch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_bw_print_preferences_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT (t.file_id,t.page_number))
    INTO v_count,v_distinct
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
    IF v_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct<>v_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer)
      WHERE t.quantity IS NULL OR t.quantity<1 OR t.quantity>p_quantity
    ) THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination quantity is invalid' USING ERRCODE='22023';
    END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
      SELECT v_id,'lamination',t.quantity,t.file_id,t.page_number
      FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
  END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration changed concurrently' USING ERRCODE='PT409'; END IF;
  RETURN public.get_bw_print_preferences_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END;
$function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.get_manual_service_configuration(uuid)'::regprocedure) IS DISTINCT FROM '64091537032932e626defe4b49d64afd' THEN RAISE EXCEPTION 'Preferences baseline differs: get_manual_service_configuration'; END IF; END $check$;

SET LOCAL ROLE swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.get_manual_service_configuration(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE b uuid;s text;
BEGIN b:=swiftpress_manual.staff_scope(p_submission_id);
 IF EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN RAISE EXCEPTION 'Manual terminal submission cannot resume configuration' USING ERRCODE='55000'; END IF;
 SELECT service_code INTO s FROM public.order_submissions WHERE id=p_submission_id;
 CASE s WHEN 'bw_print' THEN RETURN public.get_bw_print_preferences_engine(p_submission_id,b,NULL);
 WHEN 'colored_print' THEN RETURN public.get_colored_print_preferences_engine(p_submission_id,b,NULL);
 WHEN 'book_binding' THEN RETURN public.book_binding_preferences_engine(p_submission_id,b,NULL);
 WHEN 'photo_print' THEN RETURN public.get_photo_print_configuration_engine(p_submission_id,NULL,NULL,b);
 ELSE RAISE EXCEPTION 'Manual service unavailable' USING ERRCODE='55000'; END CASE;
END $function$
;

RESET ROLE;

DO $check$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.get_manual_order_submission(uuid)'::regprocedure) IS DISTINCT FROM '510f6ff2f5e9cca20f95381386cbfc0b' THEN RAISE EXCEPTION 'Preferences baseline differs: get_manual_order_submission'; END IF; END $check$;

SET LOCAL ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_manual_order_submission(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch uuid;
  v_result jsonb;
BEGIN
  v_branch:=public.current_branch_id();
  IF public.current_profile_id() IS NULL OR v_branch IS NULL OR p_submission_id IS NULL
     OR public.is_branch_admin_for(v_branch) IS NOT TRUE
     OR NOT EXISTS(SELECT 1 FROM public.branches b WHERE b.id=v_branch AND b.is_active IS TRUE) THEN
    RAISE EXCEPTION 'Active assigned Branch Admin authority is required' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'id',s.id,'service_code',s.service_code,'status',s.status,
    'created_at',s.created_at,'initiating_branch_admin_id',s.initiating_branch_admin_id,
    'configuration_locked_at',s.configuration_locked_at,'initiating_staff_name',p.full_name)
    INTO v_result
    FROM public.order_submissions s LEFT JOIN public.profiles p ON p.id=s.initiating_branch_admin_id
    WHERE s.id=p_submission_id AND s.branch_id=v_branch AND s.origin='staff_initiated';
  RETURN v_result;
END;
$function$
;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;

REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

DO $v$ BEGIN IF EXISTS ((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM preferences_members) UNION ALL (SELECT * FROM preferences_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Membership metadata changed'; END IF; IF EXISTS(SELECT 1 FROM preferences_metadata b JOIN pg_proc p USING(oid) WHERE b.value IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN RAISE EXCEPTION 'Protected function metadata changed'; END IF; END $v$;

NOTIFY pgrst,'reload schema';

COMMIT;
