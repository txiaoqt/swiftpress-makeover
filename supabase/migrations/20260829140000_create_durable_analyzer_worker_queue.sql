BEGIN;

-- Package 3: file_analyses remains the only AFA queue. These fields are
-- internal execution ownership, not customer-visible workflow state.
ALTER TABLE public.file_analyses
  ADD COLUMN worker_id text,
  ADD COLUMN lease_expires_at timestamptz,
  ADD COLUMN attempt_count integer NOT NULL DEFAULT 0;

-- Pre-Package-3 processing rows have no provable durable owner. The same
-- transaction revokes the legacy finalize RPCs, so an old request process
-- cannot persist over the new worker that later claims this queued row.
UPDATE public.file_analyses
SET status = 'queued'::public.analysis_status,
    engine_version = NULL,
    started_at = NULL,
    completed_at = NULL,
    error_code = NULL,
    error_message = NULL
WHERE status = 'processing'::public.analysis_status;

ALTER TABLE public.file_analyses
  ADD CONSTRAINT file_analyses_worker_id_safe_check
    CHECK (
      worker_id IS NULL
      OR (
        pg_catalog.length(worker_id) BETWEEN 1 AND 128
        AND worker_id !~ '[[:cntrl:]]'
      )
    ),
  ADD CONSTRAINT file_analyses_attempt_count_check
    CHECK (attempt_count >= 0),
  ADD CONSTRAINT file_analyses_processing_ownership_check
    CHECK (
      (
        worker_id IS NULL
        AND lease_expires_at IS NULL
      )
      OR (
        status = 'processing'::public.analysis_status
        AND worker_id IS NOT NULL
        AND lease_expires_at IS NOT NULL
      )
    );

CREATE INDEX file_analyses_durable_queue_order_idx
ON public.file_analyses (created_at, id)
WHERE status = 'queued'::public.analysis_status;

GRANT SELECT (created_at, worker_id, lease_expires_at, attempt_count)
ON public.file_analyses TO swiftpress_file_analysis_owner;
GRANT UPDATE (worker_id, lease_expires_at, attempt_count)
ON public.file_analyses TO swiftpress_file_analysis_owner;
GRANT TRIGGER ON public.file_analyses TO swiftpress_file_analysis_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.claim_next_registered_customer_file_analysis(
  p_worker_id text,
  p_engine_version text,
  p_workload_class text,
  p_lease_seconds integer,
  p_max_attempts integer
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
    RAISE EXCEPTION 'SwiftPress analyzer worker identity is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_engine_version IS NULL OR v_engine_version = ''
     OR pg_catalog.length(v_engine_version) > 255
     OR v_engine_version ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'SwiftPress analysis engine version is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_workload_class IS NULL
     OR p_workload_class NOT IN ('document', 'book_binding') THEN
    RAISE EXCEPTION 'SwiftPress analyzer workload class is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_lease_seconds IS NULL OR p_lease_seconds < 30 OR p_lease_seconds > 3600
     OR p_max_attempts IS NULL OR p_max_attempts < 1 OR p_max_attempts > 10 THEN
    RAISE EXCEPTION 'SwiftPress analyzer lease or retry configuration is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT analysis_record.id
  INTO v_analysis_id
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record ON service_record.code = submission_record.service_code
  WHERE analysis_record.status = 'queued'::public.analysis_status
    AND analysis_record.attempt_count < p_max_attempts
    AND analysis_record.service_code = submission_record.service_code
    AND (
      (p_workload_class = 'document' AND analysis_record.service_code IN ('bw_print', 'colored_print'))
      OR (p_workload_class = 'book_binding' AND analysis_record.service_code = 'book_binding')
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
        SELECT 1 FROM public.coverage_tiers AS tier_record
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
    RAISE EXCEPTION 'SwiftPress durable analysis claim changed concurrently' USING ERRCODE = '55000';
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
      WHEN analysis_record.service_code IN ('bw_print', 'colored_print') THEN COALESCE((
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
  JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = v_analysis_id;

  RETURN v_context;
END;
$function$;

CREATE FUNCTION public.renew_registered_customer_file_analysis_lease(
  p_analysis_id uuid,
  p_worker_id text,
  p_lease_seconds integer
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF p_analysis_id IS NULL OR p_worker_id IS NULL OR pg_catalog.btrim(p_worker_id) = ''
     OR p_lease_seconds IS NULL OR p_lease_seconds < 30 OR p_lease_seconds > 3600 THEN
    RAISE EXCEPTION 'SwiftPress analyzer lease renewal input is invalid' USING ERRCODE = '22023';
  END IF;
  UPDATE public.file_analyses
  SET lease_expires_at = pg_catalog.clock_timestamp()
    + (p_lease_seconds * interval '1 second')
  WHERE id = p_analysis_id
    AND status = 'processing'::public.analysis_status
    AND worker_id = pg_catalog.btrim(p_worker_id)
    AND lease_expires_at > pg_catalog.clock_timestamp();
  RETURN FOUND;
END;
$function$;

CREATE FUNCTION public.recover_stale_registered_customer_file_analyses(
  p_max_attempts integer,
  p_limit integer DEFAULT 25
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_requeued integer := 0;
  v_failed integer := 0;
  v_canceled_submission_ids jsonb := '[]'::jsonb;
BEGIN
  IF p_max_attempts IS NULL OR p_max_attempts < 1 OR p_max_attempts > 10
     OR p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'SwiftPress analyzer recovery configuration is invalid' USING ERRCODE = '22023';
  END IF;

  WITH stale AS (
    SELECT analysis_record.id,
           analysis_record.attempt_count,
           file_record.submission_id,
           submission_record.status = 'expired'::public.submission_status AS is_canceled
    FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE analysis_record.status = 'processing'::public.analysis_status
      AND analysis_record.worker_id IS NOT NULL
      AND analysis_record.lease_expires_at <= pg_catalog.clock_timestamp()
    ORDER BY analysis_record.lease_expires_at, analysis_record.id
    LIMIT p_limit
    FOR UPDATE OF analysis_record, submission_record SKIP LOCKED
  ), recovered AS (
    UPDATE public.file_analyses AS analysis_record
    SET status = CASE WHEN stale.is_canceled OR stale.attempt_count >= p_max_attempts
          THEN 'failed'::public.analysis_status ELSE 'queued'::public.analysis_status END,
        engine_version = CASE WHEN stale.is_canceled OR stale.attempt_count >= p_max_attempts
          THEN analysis_record.engine_version ELSE NULL END,
        started_at = CASE WHEN stale.is_canceled OR stale.attempt_count >= p_max_attempts
          THEN analysis_record.started_at ELSE NULL END,
        completed_at = CASE WHEN stale.is_canceled OR stale.attempt_count >= p_max_attempts
          THEN pg_catalog.clock_timestamp() ELSE NULL END,
        total_pages = NULL,
        summary = '{}'::jsonb,
        error_code = CASE WHEN stale.is_canceled THEN 'canceled'
          WHEN stale.attempt_count >= p_max_attempts THEN 'worker_lost_max_attempts' ELSE NULL END,
        error_message = CASE WHEN stale.is_canceled THEN 'Active order canceled by customer.'
          WHEN stale.attempt_count >= p_max_attempts THEN 'Analysis worker ownership expired too many times.' ELSE NULL END
    FROM stale
    WHERE analysis_record.id = stale.id
    RETURNING analysis_record.status, analysis_record.file_id, analysis_record.error_code
  )
  SELECT pg_catalog.count(*) FILTER (WHERE status = 'queued'::public.analysis_status),
         pg_catalog.count(*) FILTER (WHERE status = 'failed'::public.analysis_status),
         COALESCE(
           pg_catalog.jsonb_agg(DISTINCT file_record.submission_id)
             FILTER (WHERE recovered.error_code = 'canceled'),
           '[]'::jsonb
         )
  INTO v_requeued, v_failed, v_canceled_submission_ids
  FROM recovered
  JOIN public.order_files AS file_record ON file_record.id = recovered.file_id;

  RETURN pg_catalog.jsonb_build_object(
    'requeued', v_requeued,
    'failed', v_failed,
    'canceled_submission_ids', v_canceled_submission_ids
  );
END;
$function$;

CREATE FUNCTION public.complete_registered_customer_file_analysis_attempt(
  p_analysis_id uuid,
  p_worker_id text,
  p_total_pages integer,
  p_summary jsonb,
  p_page_results jsonb
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  PERFORM 1 FROM public.file_analyses
  WHERE id = p_analysis_id
    AND status = 'processing'::public.analysis_status
    AND worker_id = pg_catalog.btrim(p_worker_id)
    AND lease_expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress analysis attempt is no longer owned by this worker' USING ERRCODE = 'P0002';
  END IF;
  RETURN public.complete_registered_customer_file_analysis(
    p_analysis_id, p_total_pages, p_summary, p_page_results
  );
END;
$function$;

CREATE FUNCTION public.fail_registered_customer_file_analysis_attempt(
  p_analysis_id uuid,
  p_worker_id text,
  p_error_code text,
  p_error_message text
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  PERFORM 1 FROM public.file_analyses
  WHERE id = p_analysis_id
    AND status = 'processing'::public.analysis_status
    AND worker_id = pg_catalog.btrim(p_worker_id)
    AND lease_expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress analysis attempt is no longer owned by this worker' USING ERRCODE = 'P0002';
  END IF;
  RETURN public.fail_registered_customer_file_analysis(
    p_analysis_id, p_error_code, p_error_message
  );
END;
$function$;

CREATE FUNCTION public.release_registered_customer_file_analysis_attempt(
  p_analysis_id uuid,
  p_worker_id text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_submission_status public.submission_status;
BEGIN
  SELECT file_record.submission_id, submission_record.status
  INTO v_submission_id, v_submission_status
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.status = 'processing'::public.analysis_status
    AND analysis_record.worker_id = pg_catalog.btrim(p_worker_id)
  FOR UPDATE OF analysis_record, submission_record;

  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('released', false, 'canceled_submission_id', NULL);
  END IF;

  IF v_submission_status = 'expired'::public.submission_status THEN
    UPDATE public.file_analyses
    SET status = 'failed'::public.analysis_status,
        total_pages = NULL,
        summary = '{}'::jsonb,
        error_code = 'canceled',
        error_message = 'Active order canceled by customer.',
        completed_at = pg_catalog.clock_timestamp()
    WHERE id = p_analysis_id;
    RETURN pg_catalog.jsonb_build_object(
      'released', true,
      'canceled_submission_id', v_submission_id
    );
  END IF;

  UPDATE public.file_analyses
  SET status = 'queued'::public.analysis_status,
      engine_version = NULL,
      started_at = NULL,
      completed_at = NULL,
      error_code = NULL,
      error_message = NULL,
      attempt_count = pg_catalog.greatest(attempt_count - 1, 0)
  WHERE id = p_analysis_id;
  RETURN pg_catalog.jsonb_build_object('released', true, 'canceled_submission_id', NULL);
END;
$function$;

CREATE FUNCTION public.clear_file_analysis_worker_ownership()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.status <> 'processing'::public.analysis_status THEN
    NEW.worker_id := NULL;
    NEW.lease_expires_at := NULL;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER clear_file_analysis_worker_ownership
BEFORE UPDATE OF status ON public.file_analyses
FOR EACH ROW
EXECUTE FUNCTION public.clear_file_analysis_worker_ownership();

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE TRIGGER ON public.file_analyses FROM swiftpress_file_analysis_owner;

REVOKE ALL ON FUNCTION
  public.claim_registered_customer_file_analysis(uuid, text),
  public.complete_registered_customer_file_analysis(uuid, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis(uuid, text, text),
  public.claim_next_registered_customer_file_analysis(text, text, text, integer, integer),
  public.renew_registered_customer_file_analysis_lease(uuid, text, integer),
  public.recover_stale_registered_customer_file_analyses(integer, integer),
  public.complete_registered_customer_file_analysis_attempt(uuid, text, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis_attempt(uuid, text, text, text),
  public.release_registered_customer_file_analysis_attempt(uuid, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.claim_next_registered_customer_file_analysis(text, text, text, integer, integer),
  public.renew_registered_customer_file_analysis_lease(uuid, text, integer),
  public.recover_stale_registered_customer_file_analyses(integer, integer),
  public.complete_registered_customer_file_analysis_attempt(uuid, text, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis_attempt(uuid, text, text, text),
  public.release_registered_customer_file_analysis_attempt(uuid, text)
TO service_role;

REVOKE ALL ON FUNCTION public.clear_file_analysis_worker_ownership()
FROM PUBLIC, anon, authenticated, service_role;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (membership_record.roleid = 'swiftpress_file_analysis_owner'::regrole
       OR membership_record.member = 'swiftpress_file_analysis_owner'::regrole)
      AND (membership_record.inherit_option OR membership_record.set_option)
  ) THEN
    RAISE EXCEPTION 'swiftpress_file_analysis_owner retains unsafe role membership';
  END IF;
END;
$$;

COMMIT;
