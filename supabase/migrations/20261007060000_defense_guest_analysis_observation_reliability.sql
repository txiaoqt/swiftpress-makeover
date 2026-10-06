BEGIN;

-- Temporary self-granted SET authority preserves existing ADMIN-only membership.
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.get_guest_analysis_overview(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_service_code text;
  v_invalid boolean;
  v_state text;
  v_files jsonb;
BEGIN
  PERFORM public.validate_guest_access_token(p_session_id, p_access_token);

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress submission identifier must not be NULL' USING ERRCODE = '22004';
  END IF;

  SELECT submission_record.service_code INTO v_service_code
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.service_code IN ('bw_print', 'colored_print', 'book_binding');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest AFA results are unavailable' USING ERRCODE = 'P0002';
  END IF;

  -- Unique file_analyses_file_key bounds this to one row per active file.
  -- Keep the service comparison in validation so a mismatch cannot look absent.
  WITH file_set AS MATERIALIZED (
    SELECT file_record.id AS file_id, file_record.file_sequence,
      file_record.original_file_name, file_record.validation_status,
      analysis_record.id AS analysis_id, analysis_record.service_code AS analysis_service,
      analysis_record.status AS analysis_status, analysis_record.total_pages
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id = file_record.id
    WHERE file_record.submission_id = p_submission_id AND file_record.deleted_at IS NULL
  )
  SELECT COALESCE(pg_catalog.bool_or(analysis_id IS NOT NULL AND (
      analysis_service IS DISTINCT FROM v_service_code
      OR validation_status IS DISTINCT FROM 'valid'
      OR (analysis_status = 'completed' AND total_pages IS NULL)
      OR (analysis_status <> 'completed' AND total_pages IS NOT NULL)
    )), false),
    CASE
      WHEN pg_catalog.bool_or(analysis_status = 'failed') THEN 'failed'
      WHEN pg_catalog.count(*) > 0
        AND pg_catalog.bool_and(COALESCE(analysis_status = 'completed', false)) THEN 'completed'
      WHEN pg_catalog.bool_or(analysis_status = 'processing') THEN 'processing'
      WHEN pg_catalog.bool_or(analysis_status = 'queued') THEN 'queued'
      ELSE 'idle'
    END,
    COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id', file_id, 'file_sequence', file_sequence,
      'original_file_name', original_file_name, 'validation_status', validation_status,
      'analysis', CASE WHEN analysis_id IS NULL THEN NULL
        ELSE pg_catalog.jsonb_build_object('status', analysis_status, 'total_pages', total_pages) END
    ) ORDER BY file_sequence), '[]'::jsonb)
  INTO v_invalid, v_state, v_files FROM file_set;

  IF v_invalid THEN
    RAISE EXCEPTION 'SwiftPress persisted AFA results are inconsistent' USING ERRCODE = '55000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', p_submission_id, 'service_code', v_service_code,
    'state', v_state, 'files', v_files
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.get_guest_analysis_overview(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_analysis_overview(uuid,text,uuid) TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
NOTIFY pgrst, 'reload schema';
COMMIT;
