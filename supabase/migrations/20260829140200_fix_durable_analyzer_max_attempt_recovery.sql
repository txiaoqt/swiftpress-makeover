BEGIN;

-- The isolated analysis owner must temporarily be able to replace its
-- recovery function. Both authorities are removed before commit.
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.recover_stale_registered_customer_file_analyses(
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
    RAISE EXCEPTION 'SwiftPress analyzer recovery configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  WITH stale AS MATERIALIZED (
    SELECT analysis_record.id,
           analysis_record.attempt_count,
           file_record.submission_id,
           submission_record.status AS observed_submission_status,
           submission_record.configuration_locked_at
    FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record
      ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE analysis_record.status = 'processing'::public.analysis_status
      AND analysis_record.worker_id IS NOT NULL
      AND analysis_record.lease_expires_at <= pg_catalog.clock_timestamp()
    ORDER BY analysis_record.lease_expires_at, analysis_record.id
    LIMIT p_limit
    FOR UPDATE OF analysis_record SKIP LOCKED
  ), submission_locks AS MATERIALIZED (
    SELECT submission_record.id,
           submission_record.status
    FROM public.order_submissions AS submission_record
    JOIN stale ON stale.submission_id = submission_record.id
    WHERE stale.configuration_locked_at IS NULL
      AND submission_record.configuration_locked_at IS NULL
    FOR UPDATE OF submission_record
  ), recoverable AS (
    SELECT stale.id,
           stale.attempt_count,
           stale.submission_id,
           CASE
             WHEN stale.configuration_locked_at IS NULL
               THEN submission_locks.status
             ELSE stale.observed_submission_status
           END AS submission_status
    FROM stale
    LEFT JOIN submission_locks
      ON submission_locks.id = stale.submission_id
    WHERE stale.configuration_locked_at IS NOT NULL
       OR submission_locks.id IS NOT NULL
  ), recovered AS (
    UPDATE public.file_analyses AS analysis_record
    SET status = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            OR recoverable.attempt_count >= p_max_attempts
          THEN 'failed'::public.analysis_status
          ELSE 'queued'::public.analysis_status
        END,
        engine_version = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            OR recoverable.attempt_count >= p_max_attempts
          THEN analysis_record.engine_version
          ELSE NULL
        END,
        started_at = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            OR recoverable.attempt_count >= p_max_attempts
          THEN analysis_record.started_at
          ELSE NULL
        END,
        completed_at = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            OR recoverable.attempt_count >= p_max_attempts
          THEN pg_catalog.clock_timestamp()
          ELSE NULL
        END,
        total_pages = NULL,
        summary = '{}'::jsonb,
        error_code = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            THEN 'canceled'
          WHEN recoverable.attempt_count >= p_max_attempts
            THEN 'worker_lost_max_attempts'
          ELSE NULL
        END,
        error_message = CASE
          WHEN recoverable.submission_status = 'expired'::public.submission_status
            THEN 'Active order canceled by customer.'
          WHEN recoverable.attempt_count >= p_max_attempts
            THEN 'Analysis worker ownership expired too many times.'
          ELSE NULL
        END
    FROM recoverable
    WHERE analysis_record.id = recoverable.id
    RETURNING analysis_record.status,
              analysis_record.file_id,
              analysis_record.error_code
  )
  SELECT pg_catalog.count(*)
           FILTER (WHERE status = 'queued'::public.analysis_status),
         pg_catalog.count(*)
           FILTER (WHERE status = 'failed'::public.analysis_status),
         COALESCE(
           pg_catalog.jsonb_agg(DISTINCT file_record.submission_id)
             FILTER (WHERE recovered.error_code = 'canceled'),
           '[]'::jsonb
         )
  INTO v_requeued, v_failed, v_canceled_submission_ids
  FROM recovered
  JOIN public.order_files AS file_record
    ON file_record.id = recovered.file_id;

  RETURN pg_catalog.jsonb_build_object(
    'requeued', v_requeued,
    'failed', v_failed,
    'canceled_submission_ids', v_canceled_submission_ids
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.recover_stale_registered_customer_file_analyses(integer, integer)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.recover_stale_registered_customer_file_analyses(integer, integer)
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
