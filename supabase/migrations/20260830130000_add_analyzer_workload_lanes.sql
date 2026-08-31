BEGIN;

GRANT SELECT (size_bytes)
ON public.order_files
TO swiftpress_file_analysis_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.claim_next_registered_customer_file_analysis_lane(
  p_worker_id text,
  p_engine_version text,
  p_workload_class text,
  p_lease_seconds integer,
  p_max_attempts integer,
  p_interactive_max_pages integer,
  p_interactive_max_bytes integer
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_worker_id text := pg_catalog.btrim(p_worker_id);
  v_engine_version text := pg_catalog.btrim(p_engine_version);
  v_analysis_id uuid;
  v_context jsonb;
BEGIN
  IF p_worker_id IS NULL OR v_worker_id = ''
     OR pg_catalog.length(v_worker_id) > 128
     OR v_worker_id ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'SwiftPress analyzer worker identity is invalid'
      USING ERRCODE = '22023';
  END IF;
  IF p_engine_version IS NULL OR v_engine_version = ''
     OR pg_catalog.length(v_engine_version) > 255
     OR v_engine_version ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'SwiftPress analysis engine version is invalid'
      USING ERRCODE = '22023';
  END IF;
  IF p_workload_class IS NULL
     OR p_workload_class NOT IN ('interactive', 'general') THEN
    RAISE EXCEPTION 'SwiftPress analyzer workload class is invalid'
      USING ERRCODE = '22023';
  END IF;
  IF p_lease_seconds IS NULL OR p_lease_seconds < 30 OR p_lease_seconds > 3600
     OR p_max_attempts IS NULL OR p_max_attempts < 1 OR p_max_attempts > 10
     OR p_interactive_max_pages IS NULL
     OR p_interactive_max_pages < 1 OR p_interactive_max_pages > 100
     OR p_interactive_max_bytes IS NULL
     OR p_interactive_max_bytes < 1 OR p_interactive_max_bytes > 104857600 THEN
    RAISE EXCEPTION 'SwiftPress analyzer lane configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT analysis_record.id
  INTO v_analysis_id
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE analysis_record.status = 'queued'::public.analysis_status
    AND analysis_record.attempt_count < p_max_attempts
    AND analysis_record.service_code = submission_record.service_code
    AND analysis_record.service_code IN ('bw_print', 'colored_print', 'book_binding')
    AND (
      p_workload_class = 'general'
      OR (
        p_workload_class = 'interactive'
        AND file_record.page_count <= p_interactive_max_pages
        AND file_record.size_bytes <= p_interactive_max_bytes
      )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.file_analyses AS active_analysis
      JOIN public.order_files AS active_file
        ON active_file.id = active_analysis.file_id
      WHERE active_analysis.status = 'processing'::public.analysis_status
        AND active_file.submission_id = file_record.submission_id
    )
    AND service_record.requires_afa = true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope = 'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status = 'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type = 'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status = 'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND (
      analysis_record.service_code = 'book_binding'
      OR EXISTS (
        SELECT 1
        FROM public.coverage_tiers AS tier_record
        WHERE tier_record.service_code = analysis_record.service_code
          AND tier_record.is_active = true
      )
    )
  ORDER BY analysis_record.created_at, analysis_record.id
  LIMIT 1
  FOR UPDATE OF analysis_record, submission_record SKIP LOCKED;

  IF v_analysis_id IS NULL THEN
    RETURN NULL;
  END IF;

  UPDATE public.file_analyses AS analysis_record
  SET status = 'processing'::public.analysis_status,
      engine_version = v_engine_version,
      started_at = pg_catalog.clock_timestamp(),
      completed_at = NULL,
      error_code = NULL,
      error_message = NULL,
      worker_id = v_worker_id,
      lease_expires_at = pg_catalog.clock_timestamp()
        + (p_lease_seconds * interval '1 second'),
      attempt_count = analysis_record.attempt_count + 1
  WHERE analysis_record.id = v_analysis_id
    AND analysis_record.status = 'queued'::public.analysis_status;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress durable analysis claim changed concurrently'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'analysis_id', analysis_record.id,
    'file_id', file_record.id,
    'submission_id', submission_record.id,
    'service_code', analysis_record.service_code,
    'extension', file_record.extension,
    'mime_type', file_record.mime_type,
    'page_count', file_record.page_count,
    'original_bucket', file_record.original_bucket,
    'original_object_path', file_record.original_object_path,
    'preview_bucket', file_record.preview_bucket,
    'preview_object_path', file_record.preview_object_path,
    'engine_version', analysis_record.engine_version,
    'worker_id', analysis_record.worker_id,
    'attempt_count', analysis_record.attempt_count,
    'queued_at', analysis_record.created_at,
    'lease_expires_at', analysis_record.lease_expires_at,
    'coverage_tiers', CASE
      WHEN analysis_record.service_code IN ('bw_print', 'colored_print')
      THEN COALESCE((
        SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'coverage_tier_id', tier_record.id,
          'tier_code', tier_record.tier_code,
          'display_name', tier_record.display_name,
          'trigger_type', tier_record.trigger_type,
          'minimum_coverage_pct', tier_record.minimum_coverage_pct,
          'maximum_coverage_pct', tier_record.maximum_coverage_pct
        ) ORDER BY tier_record.sort_order, tier_record.tier_code)
        FROM public.coverage_tiers AS tier_record
        WHERE tier_record.service_code = analysis_record.service_code
          AND tier_record.is_active = true
      ), '[]'::jsonb)
      ELSE NULL
    END
  )
  INTO v_context
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = v_analysis_id;

  RETURN v_context;
END;
$function$;

REVOKE ALL ON FUNCTION
  public.claim_next_registered_customer_file_analysis_lane(
    text, text, text, integer, integer, integer, integer
  )
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.claim_next_registered_customer_file_analysis_lane(
    text, text, text, integer, integer, integer, integer
  )
TO service_role;

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (membership_record.roleid = 'swiftpress_file_analysis_owner'::regrole
       OR membership_record.member = 'swiftpress_file_analysis_owner'::regrole)
      AND (membership_record.inherit_option OR membership_record.set_option)
  ) THEN
    RAISE EXCEPTION 'swiftpress_file_analysis_owner retains unsafe role membership';
  END IF;
END;
$$;

COMMIT;
