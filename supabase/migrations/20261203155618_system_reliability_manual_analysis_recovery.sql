-- Add only the missing service-only Manual completion reconciliation read.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE recovery_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_file_analysis_owner;
CREATE FUNCTION public.get_manual_file_analysis_state(p_analysis_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_state jsonb;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Service authority required' USING ERRCODE='42501';
  END IF;
  IF p_analysis_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress analysis identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'analysis_id', analysis_record.id,
    'file_id', file_record.id,
    'service_code', analysis_record.service_code,
    'status', analysis_record.status,
    'engine_version', analysis_record.engine_version,
    'validated_page_count', file_record.page_count,
    'total_pages', analysis_record.total_pages,
    'summary', analysis_record.summary,
    'error_code', analysis_record.error_code,
    'error_message', analysis_record.error_message,
    'started_at', analysis_record.started_at,
    'completed_at', analysis_record.completed_at,
    'page_analysis_count', (
      SELECT pg_catalog.count(*)
      FROM public.file_page_analyses AS page_record
      WHERE page_record.file_analysis_id = analysis_record.id
    )
  )
  INTO v_state
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.service_code = submission_record.service_code
    AND analysis_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND service_record.requires_afa = true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope =
      'walk_in_temporary'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status =
      'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type =
      'walk_in'::public.order_type
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.origin='staff_initiated'
    AND public.swiftpress_manual_processing_for(submission_record.id)
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF v_state IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Manual file analysis state is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_state;
END;
$function$;


REVOKE ALL ON FUNCTION public.get_manual_file_analysis_state(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_manual_file_analysis_state(uuid) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM recovery_members) UNION ALL (SELECT * FROM recovery_members EXCEPT SELECT * FROM pg_auth_members))
 THEN RAISE EXCEPTION 'Manual recovery memberships changed' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
