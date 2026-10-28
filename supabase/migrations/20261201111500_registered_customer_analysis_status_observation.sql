-- Status observation intentionally never reads page-level analysis results.
BEGIN;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_registered_customer_file_analysis_status(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid := public.current_profile_id();
  v_service_code text;
  v_files jsonb;
  v_inconsistent boolean;
BEGIN
  IF v_profile_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer'::public.user_role THEN
    RAISE EXCEPTION 'SwiftPress analysis status requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress submission identifier must not be NULL' USING ERRCODE='22004';
  END IF;
  SELECT s.service_code INTO v_service_code
  FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.customer_id=v_profile_id
    AND s.order_type='registered' AND s.guest_session_id IS NULL
    AND s.status='draft' AND s.branch_locked_at IS NOT NULL
    AND s.configuration_locked_at IS NULL
    AND s.service_code IN ('bw_print','colored_print','book_binding');
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Registered-Customer analysis status is unavailable' USING ERRCODE='P0002';
  END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'file_id',f.id,'analysis',CASE WHEN a.id IS NULL THEN NULL
      ELSE jsonb_build_object('status',a.status) END) ORDER BY f.file_sequence),'[]'::jsonb),
    COALESCE(bool_or(a.id IS NOT NULL AND
      (a.service_code IS DISTINCT FROM v_service_code OR f.validation_status IS DISTINCT FROM 'valid'::public.file_validation_status)),false)
  INTO v_files,v_inconsistent
  FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id
  WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  IF v_inconsistent THEN
    RAISE EXCEPTION 'SwiftPress persisted analysis status is inconsistent' USING ERRCODE='55000';
  END IF;
  RETURN jsonb_build_object('submission_id',p_submission_id,'files',v_files);
END;
$function$;
REVOKE ALL ON FUNCTION public.get_registered_customer_file_analysis_status(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_file_analysis_status(uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
NOTIFY pgrst, 'reload schema';
COMMIT;
