-- SWIFTPRESS DB-1A: final Guest pre-payment analysis, configuration, cost, and Proceed contract.
-- Forward-only integration against the completed Branch Admin/Tarpaulin baseline.
-- Each reconciled RPC is defined once in dependency-safe order.
BEGIN;
-- Final contract source reconciled from 20260906161000_create_guest_file_analysis_adapter.sql

GRANT SELECT (expires_at) ON public.order_submissions TO swiftpress_file_analysis_owner;
CREATE POLICY order_submissions_file_analysis_owner_select_walk_in ON public.order_submissions FOR SELECT TO swiftpress_file_analysis_owner USING (order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND (expires_at>pg_catalog.clock_timestamp() OR (status='expired' AND service_code IN('bw_print','colored_print','book_binding'))));
CREATE POLICY order_files_file_analysis_owner_select_walk_in ON public.order_files FOR SELECT TO swiftpress_file_analysis_owner USING (storage_scope='walk_in_temporary' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL));
CREATE POLICY file_analyses_file_analysis_owner_insert_walk_in ON public.file_analyses FOR INSERT TO swiftpress_file_analysis_owner WITH CHECK (service_code IN('bw_print','colored_print','book_binding') AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id JOIN public.services v ON v.code=s.service_code WHERE f.id=file_analyses.file_id AND f.deleted_at IS NULL AND f.storage_scope='walk_in_temporary' AND f.order_id IS NULL AND f.validation_status='valid' AND f.page_count>0 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.service_code=file_analyses.service_code AND v.requires_afa));
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.queue_guest_file_analysis(
  p_file_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_analysis_id uuid;
  v_service_code text;
  v_existing_service_code text;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress file identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:file-analysis:file:' || p_file_id::text,
      0
    )
  );

  SELECT submission_record.service_code
  INTO v_service_code
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE file_record.id = p_file_id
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
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
    AND submission_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND service_record.requires_afa = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Guest file is not eligible for Automated File Analysis'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    analysis_record.id,
    analysis_record.service_code
  INTO
    v_analysis_id,
    v_existing_service_code
  FROM public.file_analyses AS analysis_record
  WHERE analysis_record.file_id = p_file_id;

  IF FOUND THEN
    IF v_existing_service_code IS DISTINCT FROM v_service_code THEN
      RAISE EXCEPTION
        'SwiftPress existing file analysis conflicts with the persisted submission service'
        USING ERRCODE = '55000';
    END IF;

    RETURN v_analysis_id;
  END IF;

  v_analysis_id := pg_catalog.gen_random_uuid();

  INSERT INTO public.file_analyses (
    id,
    file_id,
    service_code,
    status
  )
  VALUES (
    v_analysis_id,
    p_file_id,
    v_service_code,
    'queued'::public.analysis_status
  );

  RETURN v_analysis_id;
END;
$function$;
CREATE FUNCTION public.get_guest_file_analysis_state(
  p_analysis_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_state jsonb;
BEGIN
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
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF v_state IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Guest file analysis state is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_state;
END;
$function$;
CREATE FUNCTION public.claim_next_guest_file_analysis_lane(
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
    AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status = 'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND file_record.storage_scope='walk_in_temporary'
    AND submission_record.order_type = 'walk_in'::public.order_type
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.status = 'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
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
CREATE FUNCTION public.get_guest_canonical_analysis_artifact(p_analysis_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  SELECT pg_catalog.jsonb_build_object(
    'file_id',file_record.id,
    'extension',file_record.extension,
    'canonical_bucket',CASE file_record.extension WHEN 'pdf' THEN file_record.original_bucket ELSE file_record.preview_bucket END,
    'canonical_object_path',CASE file_record.extension WHEN 'pdf' THEN file_record.original_object_path ELSE file_record.preview_object_path END,
    'canonical_mime_type','application/pdf',
    'canonical_sha256_hex',file_record.canonical_sha256_hex,
    'canonical_page_count',file_record.page_count
  ) INTO v_result
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id
  WHERE analysis_record.id=p_analysis_id
    AND analysis_record.status='processing'
    AND analysis_record.service_code IN ('bw_print','colored_print','book_binding')
    AND file_record.extension IN ('pdf','docx')
    AND file_record.validation_status='valid'
    AND file_record.canonical_sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND file_record.order_id IS NULL AND file_record.deleted_at IS NULL
    AND submission_record.status='draft'
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type='walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
    AND CASE file_record.extension
      WHEN 'pdf' THEN file_record.mime_type='application/pdf'
        AND file_record.canonical_sha256_hex=file_record.sha256_hex
        AND file_record.original_bucket IS NOT NULL AND file_record.original_object_path IS NOT NULL
      WHEN 'docx' THEN file_record.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        AND file_record.preview_bucket IS NOT NULL AND file_record.preview_object_path IS NOT NULL
        AND file_record.preview_generated_at IS NOT NULL
      ELSE false END;
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical analysis artifact is unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN v_result;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.queue_guest_file_analysis(uuid),public.get_guest_file_analysis_state(uuid),public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer),public.get_guest_canonical_analysis_artifact(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.queue_guest_file_analysis(uuid),public.get_guest_file_analysis_state(uuid),public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer),public.get_guest_canonical_analysis_artifact(uuid) TO service_role;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

-- Final contract source reconciled from 20260906162000_fix_guest_file_analysis_visibility.sql

CREATE POLICY file_analyses_file_analysis_owner_select_walk_in
ON public.file_analyses
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'walk_in_temporary'
      AND file_record.order_id IS NULL
      AND file_record.deleted_at IS NULL
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND (
        (
          submission_record.status = 'draft'
          AND submission_record.configuration_locked_at IS NULL
          AND submission_record.expires_at > pg_catalog.clock_timestamp()
        )
        OR (
          submission_record.status = 'expired'
          AND (
            file_analyses.status = 'processing'
            OR (
              file_analyses.status = 'failed'
              AND file_analyses.error_code = 'canceled'
              AND file_analyses.completed_at IS NOT NULL
              AND file_analyses.worker_id IS NULL
              AND file_analyses.lease_expires_at IS NULL
            )
          )
        )
      )
  )
);

-- Final contract source reconciled from 20260906163000_allow_guest_analysis_submission_lock.sql

CREATE POLICY order_submissions_file_analysis_owner_guest_lock
ON public.order_submissions
FOR UPDATE
TO swiftpress_file_analysis_owner
USING (
  order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND branch_locked_at IS NOT NULL
  AND (
    (
      status = 'draft'
      AND configuration_locked_at IS NULL
      AND expires_at > pg_catalog.clock_timestamp()
    )
    OR (
      status = 'expired'
      AND configuration_locked_at IS NULL
    )
  )
)
WITH CHECK (
  order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'draft'
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
  AND expires_at > pg_catalog.clock_timestamp()
);

-- Final contract source reconciled from 20260906164000_create_guest_file_analysis_result_read.sql

GRANT EXECUTE ON FUNCTION public.validate_guest_access_token(uuid,text) TO swiftpress_file_analysis_owner;
GRANT SELECT (file_sequence,original_file_name) ON public.order_files TO swiftpress_file_analysis_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_file_analysis_owner;
CREATE FUNCTION public.get_guest_file_analysis_results(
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
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;
  v_files jsonb;
BEGIN
  PERFORM public.validate_guest_access_token(p_session_id, p_access_token);

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- The established protected-owner submission policy applies
  -- trusted request identity and makes other-customer and missing
  -- submissions share the same result.
  SELECT
    submission_record.service_code,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_service_code,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Guest AFA results are unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
       'draft'::public.submission_status
     OR v_branch_locked_at IS NULL
     OR v_configuration_locked_at IS NOT NULL
     OR v_service_code NOT IN (
       'bw_print',
       'colored_print',
       'book_binding'
     ) THEN
    RAISE EXCEPTION
      'SwiftPress Guest AFA results are unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  -- Reject contradictory persisted relationships before building
  -- a customer-facing projection.
  IF EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
      AND analysis_record.service_code <> v_service_code
  ) THEN
    RAISE EXCEPTION
      'SwiftPress persisted AFA results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
      AND (
        file_record.validation_status IS DISTINCT FROM
          'valid'::public.file_validation_status
        OR
        (
          analysis_record.status =
            'completed'::public.analysis_status
          AND analysis_record.total_pages IS NULL
        )
        OR (
          analysis_record.status <>
            'completed'::public.analysis_status
          AND analysis_record.total_pages IS NOT NULL
        )
        OR (
          analysis_record.service_code = 'book_binding'
          AND EXISTS (
            SELECT 1
            FROM public.file_page_analyses AS page_record
            WHERE page_record.file_analysis_id =
              analysis_record.id
          )
        )
        OR (
          analysis_record.status <>
            'completed'::public.analysis_status
          AND EXISTS (
            SELECT 1
            FROM public.file_page_analyses AS page_record
            WHERE page_record.file_analysis_id =
              analysis_record.id
          )
        )
        OR (
          analysis_record.status =
            'completed'::public.analysis_status
          AND analysis_record.service_code IN (
            'bw_print',
            'colored_print'
          )
          AND (
            SELECT
              pg_catalog.count(*) <>
                analysis_record.total_pages
              OR pg_catalog.min(page_record.page_number) <> 1
              OR pg_catalog.max(page_record.page_number) <>
                analysis_record.total_pages
            FROM public.file_page_analyses AS page_record
            WHERE page_record.file_analysis_id =
              analysis_record.id
          )
        )
      )
  ) THEN
    RAISE EXCEPTION
      'SwiftPress persisted AFA results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id',
        file_record.id,
        'file_sequence',
        file_record.file_sequence,
        'original_file_name',
        file_record.original_file_name,
        'validation_status',
        file_record.validation_status,
        'analysis',
        CASE
          WHEN analysis_record.id IS NULL THEN NULL
          ELSE pg_catalog.jsonb_build_object(
            'status',
            analysis_record.status,
            'total_pages',
            analysis_record.total_pages,
            'pages',
            CASE
              WHEN analysis_record.service_code = 'book_binding'
                THEN '[]'::jsonb
              ELSE COALESCE(
                (
                  SELECT pg_catalog.jsonb_agg(
                    pg_catalog.jsonb_build_object(
                      'page_number',
                      page_record.page_number,
                      'tier_code_snapshot',
                      page_record.tier_code_snapshot,
                      'tier_name_snapshot',
                      page_record.tier_name_snapshot,
                      'has_graphic',
                      page_record.has_graphic,
                      'black_coverage_pct',
                      page_record.black_coverage_pct,
                      'colored_coverage_pct',
                      page_record.colored_coverage_pct
                    )
                    ORDER BY page_record.page_number
                  )
                  FROM public.file_page_analyses AS page_record
                  WHERE page_record.file_analysis_id =
                    analysis_record.id
                ),
                '[]'::jsonb
              )
            END
          )
        END
      )
      ORDER BY file_record.file_sequence
    ),
    '[]'::jsonb
  )
  INTO v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id',
    p_submission_id,
    'service_code',
    v_service_code,
    'files',
    v_files
  );
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.get_guest_file_analysis_results(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_file_analysis_results(uuid,text,uuid) TO service_role;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

-- Final contract source reconciled from 20260906165000_grant_guest_analysis_token_validation.sql

GRANT EXECUTE
ON FUNCTION public.validate_guest_access_token(uuid, text)
TO swiftpress_file_analysis_owner;

-- Final contract source reconciled from 20260906170000_apply_guest_analysis_token_grant_as_owner.sql

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

GRANT EXECUTE
ON FUNCTION public.validate_guest_access_token(uuid, text)
TO swiftpress_file_analysis_owner;

RESET ROLE;

REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906180000_create_actor_neutral_book_binding_engine.sql

-- Package 081 integration: Guest-only Book Binding commercial engine.
-- It is deliberately not executable by an API role; the Guest wrapper first
-- validates the bearer token and passes its fixed branch and session identity.

DROP POLICY IF EXISTS order_submissions_book_binding_engine_all
ON public.order_submissions;
CREATE POLICY order_submissions_book_binding_engine_all
ON public.order_submissions FOR ALL TO swiftpress_function_owner
USING (service_code='book_binding' AND order_type='walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL
  AND expires_at>pg_catalog.clock_timestamp() AND status IN ('draft','payment_pending'))
WITH CHECK (service_code='book_binding' AND order_type='walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL
  AND expires_at>pg_catalog.clock_timestamp() AND status IN ('draft','payment_pending'));

DROP POLICY IF EXISTS order_files_book_binding_engine_select
ON public.order_files;
CREATE POLICY order_files_book_binding_engine_select
ON public.order_files FOR SELECT TO swiftpress_function_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions s
  WHERE s.id = order_files.submission_id
    AND s.service_code = 'book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id IS NOT NULL AND s.branch_locked_at IS NOT NULL
    AND s.expires_at>pg_catalog.clock_timestamp()
));

DROP POLICY IF EXISTS file_analyses_book_binding_engine_select
ON public.file_analyses;
CREATE POLICY file_analyses_book_binding_engine_select
ON public.file_analyses FOR SELECT TO swiftpress_function_owner
USING (service_code='book_binding' AND EXISTS (
  SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=file_analyses.file_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
));

DROP POLICY IF EXISTS submission_cost_items_book_binding_engine_all
ON public.submission_cost_items;
CREATE POLICY submission_cost_items_book_binding_engine_all
ON public.submission_cost_items FOR ALL TO swiftpress_function_owner
USING (service_code='book_binding' AND EXISTS (SELECT 1 FROM public.order_submissions s
  WHERE s.id=submission_cost_items.submission_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.branch_locked_at IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.status IN ('draft','payment_pending')))
WITH CHECK (service_code='book_binding' AND EXISTS (SELECT 1 FROM public.order_submissions s
  WHERE s.id=submission_cost_items.submission_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.branch_locked_at IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.status IN ('draft','payment_pending')));

CREATE FUNCTION public.book_binding_submission_engine(
  p_operation text,
  p_submission_id uuid,
  p_guest_branch_id uuid DEFAULT NULL,
  p_guest_session_id uuid DEFAULT NULL,
  p_configuration jsonb DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_rate public.book_binding_rates%ROWTYPE;
  v_files jsonb;
  v_cost_items jsonb;
  v_file_count integer;
  v_total_pages integer;
  v_additional_pages integer;
  v_additional_blocks integer;
  v_subtotal numeric(12,2);
  v_item_total numeric(12,2);
  v_snapshot jsonb;
  v_paper_size public.paper_size;
  v_quantity integer;
  v_title_count smallint;
  v_name_count smallint;
BEGIN
  IF p_operation NOT IN ('get_configuration','set_configuration','calculate','preview','proceed')
     OR p_submission_id IS NULL
     OR p_guest_branch_id IS NULL
     OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT s.* INTO v_submission
  FROM public.order_submissions s
  WHERE s.id = p_submission_id
    AND s.service_code = 'book_binding'
    AND s.order_type = 'walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id = p_guest_session_id
    AND s.branch_id = p_guest_branch_id
    AND s.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_operation IN ('get_configuration','set_configuration','calculate')
     AND (v_submission.status <> 'draft' OR v_submission.branch_locked_at IS NULL
       OR v_submission.configuration_locked_at IS NOT NULL) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_operation IN ('get_configuration','set_configuration') THEN
    PERFORM 1
    FROM public.order_files f JOIN public.file_analyses a
      ON a.file_id=f.id AND a.service_code='book_binding'
    WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
      AND f.order_id IS NULL AND f.validation_status='valid'
      AND f.page_count>0 AND f.sha256_hex IS NOT NULL
      AND a.status='completed' AND a.total_pages=f.page_count
      AND a.engine_version IS NOT NULL AND a.completed_at IS NOT NULL;
    IF NOT FOUND OR EXISTS (
      SELECT 1 FROM public.order_files f
      LEFT JOIN public.file_analyses a ON a.file_id=f.id AND a.service_code='book_binding'
      WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
        AND (f.order_id IS NOT NULL OR f.validation_status<>'valid'
          OR f.page_count IS NULL OR f.sha256_hex IS NULL OR a.id IS NULL
          OR a.status<>'completed' OR a.total_pages<>f.page_count
          OR a.engine_version IS NULL OR a.completed_at IS NULL)
    ) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;

    IF p_operation = 'set_configuration' THEN
      IF pg_catalog.jsonb_typeof(p_configuration) <> 'object'
         OR p_configuration->>'paper_size' NOT IN ('short','a4','long')
         OR p_configuration->>'quantity' !~ '^[1-9][0-9]*$'
         OR (p_configuration->>'quantity')::numeric > 2147483647
         OR p_configuration->>'book_title_line_count' !~ '^(0|[1-9][0-9]*)$'
         OR (p_configuration->>'book_title_line_count')::numeric > 32767
         OR p_configuration->>'book_name_count' !~ '^(0|[1-9][0-9]*)$'
         OR (p_configuration->>'book_name_count')::numeric > 32767 THEN
        RAISE EXCEPTION 'SwiftPress Book Binding configuration is invalid'
          USING ERRCODE = '22023';
      END IF;
      v_paper_size := (p_configuration->>'paper_size')::public.paper_size;
      v_quantity := (p_configuration->>'quantity')::integer;
      v_title_count := (p_configuration->>'book_title_line_count')::smallint;
      v_name_count := (p_configuration->>'book_name_count')::smallint;
      UPDATE public.order_submissions SET paper_size=v_paper_size,
        quantity=v_quantity, book_title_line_count=v_title_count,
        book_name_count=v_name_count WHERE id=p_submission_id
      RETURNING * INTO v_submission;
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'submission_id',v_submission.id,'service_code','book_binding',
      'paper_size',v_submission.paper_size,'quantity',v_submission.quantity,
      'book_title_line_count',v_submission.book_title_line_count,
      'book_name_count',v_submission.book_name_count);
  END IF;

  IF p_operation = 'calculate' THEN
    IF v_submission.paper_size IS NULL OR v_submission.quantity<=0 THEN
      RAISE EXCEPTION 'SwiftPress Book Binding configuration is incomplete' USING ERRCODE='55000';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.branches b WHERE b.id=v_submission.branch_id AND b.is_active)
       OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.code='book_binding'
         AND s.is_active AND s.requires_afa AND s.queue_lane='standard'
         AND s.estimate_mode='queue_based'
         AND s.allows_walk_in_orders) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding service is unavailable or inconsistent' USING ERRCODE='55000';
    END IF;
    SELECT count(*)::integer,sum(f.page_count)::integer,
      jsonb_agg(jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,
        'original_file_name',f.original_file_name,'mime_type',f.mime_type,
        'sha256_hex',f.sha256_hex,'page_count',f.page_count,'analysis_id',a.id,
        'analysis_engine_version',a.engine_version,'analysis_completed_at',a.completed_at)
        ORDER BY f.file_sequence)
    INTO v_file_count,v_total_pages,v_files
    FROM public.order_files f JOIN public.file_analyses a
      ON a.file_id=f.id AND a.service_code='book_binding' AND a.status='completed'
      AND a.total_pages=f.page_count AND a.engine_version IS NOT NULL AND a.completed_at IS NOT NULL
    WHERE f.submission_id=p_submission_id AND f.order_id IS NULL
      AND f.storage_scope='walk_in_temporary'::public.storage_scope
      AND f.deleted_at IS NULL AND f.validation_status='valid'
      AND f.page_count IS NOT NULL AND f.sha256_hex IS NOT NULL;
    IF v_file_count=0 OR v_total_pages IS NULL OR v_file_count<>(SELECT count(*) FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete' USING ERRCODE='55000';
    END IF;
    SELECT * INTO v_rate FROM public.book_binding_rates r
    WHERE r.paper_size=v_submission.paper_size AND r.is_active;
    IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding rate is unavailable' USING ERRCODE='55000'; END IF;
    v_additional_pages:=greatest(v_total_pages-v_rate.base_page_limit,0);
    v_additional_blocks:=CASE WHEN v_rate.partial_block_policy='started_block'
      THEN (v_additional_pages+v_rate.additional_block_pages-1)/v_rate.additional_block_pages
      ELSE v_additional_pages/v_rate.additional_block_pages END;
    DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
    VALUES(p_submission_id,'book_binding_base','book_binding',v_rate.id,
      format('Book Binding base (%s, up to %s pages)',upper(v_submission.paper_size::text),v_rate.base_page_limit),
      v_submission.quantity,v_rate.base_amount,v_rate.is_provisional,
      jsonb_build_object('paper_size',v_submission.paper_size,'base_page_limit',v_rate.base_page_limit,'copies',v_submission.quantity));
    IF v_additional_blocks>0 THEN
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'book_binding_additional_pages','book_binding',v_rate.id,
        format('Additional %s-page binding block',v_rate.additional_block_pages),v_additional_blocks*v_submission.quantity,
        v_rate.additional_block_amount,v_rate.is_provisional,jsonb_build_object('additional_pages',v_additional_pages,'blocks_per_copy',v_additional_blocks,'copies',v_submission.quantity,'partial_block_policy',v_rate.partial_block_policy));
    END IF;
    IF v_submission.book_title_line_count>=v_rate.title_line_threshold OR v_submission.book_name_count>=v_rate.name_count_threshold THEN
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'book_binding_cover_surcharge','book_binding',v_rate.id,'Cover title/name surcharge',v_submission.quantity,
        v_rate.cover_surcharge_amount,v_rate.is_provisional,jsonb_build_object('title_line_count',v_submission.book_title_line_count,'name_count',v_submission.book_name_count,'title_line_threshold',v_rate.title_line_threshold,'name_count_threshold',v_rate.name_count_threshold,'copies',v_submission.quantity,'applied_once_per_copy',true));
    END IF;
    SELECT sum(c.line_amount)::numeric(12,2) INTO v_subtotal FROM public.submission_cost_items c WHERE c.submission_id=p_submission_id;
    IF v_subtotal IS NULL OR v_subtotal<=0 THEN RAISE EXCEPTION 'SwiftPress Book Binding cost could not be reconciled' USING ERRCODE='55000'; END IF;
    v_snapshot:=jsonb_build_object('version',1,'calculated_at',clock_timestamp(),'service_code','book_binding','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,'copies',v_submission.quantity,'total_pages_per_copy',v_total_pages,'book_title_line_count',v_submission.book_title_line_count,'book_name_count',v_submission.book_name_count,'rate',to_jsonb(v_rate),'files',v_files,'subtotal_amount',v_subtotal,'total_amount',v_subtotal);
    UPDATE public.order_submissions SET total_pages=v_total_pages,subtotal_amount=v_subtotal,
      finishing_amount=0,addon_amount=0,total_amount=v_subtotal,
      uses_provisional_configuration=v_rate.is_provisional,calculation_snapshot=v_snapshot
    WHERE id=p_submission_id RETURNING * INTO v_submission;
  END IF;

  IF p_operation = 'proceed' THEN
    IF v_submission.status='payment_pending' AND v_submission.configuration_locked_at IS NOT NULL THEN
      p_operation:='preview';
    ELSE
      IF v_submission.status<>'draft' OR v_submission.branch_locked_at IS NULL
         OR v_submission.configuration_locked_at IS NOT NULL OR v_submission.total_pages IS NULL
         OR v_submission.total_amount<=0 OR v_submission.calculation_snapshot='{}'::jsonb THEN
        RAISE EXCEPTION 'SwiftPress Book Binding submission is not eligible to Proceed' USING ERRCODE='55000';
      END IF;
      SELECT sum(c.line_amount)::numeric(12,2) INTO v_item_total FROM public.submission_cost_items c
      WHERE c.submission_id=p_submission_id AND c.service_code='book_binding';
      IF v_item_total IS NULL OR v_item_total<>v_submission.total_amount
         OR v_submission.subtotal_amount<>v_submission.total_amount
         OR v_submission.finishing_amount<>0 OR v_submission.addon_amount<>0 THEN
        RAISE EXCEPTION 'SwiftPress Book Binding total does not reconcile with cost items' USING ERRCODE='55000';
      END IF;
      IF EXISTS(SELECT 1 FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id
        WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND
        (f.order_id IS NOT NULL OR f.validation_status<>'valid' OR f.page_count IS NULL
         OR a.status<>'completed' OR a.total_pages<>f.page_count OR NOT EXISTS(
          SELECT 1 FROM jsonb_array_elements(v_submission.calculation_snapshot->'files') x
          WHERE x.value->>'file_id'=f.id::text AND x.value->>'sha256_hex'=f.sha256_hex
            AND (x.value->>'page_count')::integer=f.page_count AND x.value->>'analysis_id'=a.id::text))) THEN
        RAISE EXCEPTION 'SwiftPress Book Binding files or analyses changed after costing' USING ERRCODE='55000';
      END IF;
      UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=clock_timestamp(),
        calculation_snapshot=calculation_snapshot||jsonb_build_object('locked_at',clock_timestamp(),'locked_total_amount',total_amount)
      WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL RETURNING * INTO v_submission;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding submission changed concurrently' USING ERRCODE='40001'; END IF;
      p_operation:='preview';
    END IF;
  END IF;

  IF p_operation NOT IN ('preview','calculate') THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine state is invalid' USING ERRCODE='55000';
  END IF;
  IF v_submission.status NOT IN ('draft','payment_pending') OR v_submission.branch_locked_at IS NULL
     OR v_submission.total_pages IS NULL OR v_submission.total_amount<=0
     OR jsonb_typeof(v_submission.calculation_snapshot)<>'object' OR v_submission.calculation_snapshot='{}'::jsonb THEN
    RAISE EXCEPTION 'SwiftPress Book Binding cost preview is unavailable' USING ERRCODE='P0002';
  END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'page_count',f.page_count,'has_preview',f.preview_object_path IS NOT NULL) ORDER BY f.file_sequence),'[]') INTO v_files FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',c.id,'item_type',c.item_type,'description',c.description,'quantity',c.quantity,'unit_amount',c.unit_amount,'line_amount',c.line_amount,'is_provisional_snapshot',c.is_provisional_snapshot,'metadata',c.metadata) ORDER BY c.id),'[]') INTO v_cost_items FROM public.submission_cost_items c WHERE c.submission_id=p_submission_id;
  RETURN jsonb_build_object('submission_id',v_submission.id,'status',v_submission.status,
    'is_locked',v_submission.configuration_locked_at IS NOT NULL,'branch',(SELECT jsonb_build_object('id',b.id,'name',b.name,'address',b.address) FROM public.branches b WHERE b.id=v_submission.branch_id),
    'service',(SELECT jsonb_build_object('code',s.code,'display_name',s.display_name) FROM public.services s WHERE s.code='book_binding'),
    'paper_size',v_submission.paper_size,'quantity',v_submission.quantity,'book_title_line_count',v_submission.book_title_line_count,
    'book_name_count',v_submission.book_name_count,'total_pages',v_submission.total_pages,'uses_provisional_configuration',v_submission.uses_provisional_configuration,
    'calculation_snapshot',v_submission.calculation_snapshot,'files',v_files,'cost_items',v_cost_items,
    'subtotal_amount',v_submission.subtotal_amount,'total_amount',v_submission.total_amount);
END;
$function$;

-- Guest-only adapters call the new internal helper. Existing Registered
-- Book Binding entry points remain untouched by this migration.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_customer_configuration_owner,swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)
TO swiftpress_function_owner;
-- Guest wrappers authenticate the bearer token before calling the helper.
CREATE FUNCTION public.get_guest_book_binding_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.book_binding_configuration_engine(p_submission_id,b,p_session_id);END $f$;
CREATE FUNCTION public.set_guest_book_binding_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid,p_paper_size public.paper_size,p_quantity integer,p_book_title_line_count smallint,p_book_name_count smallint) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.set_book_binding_configuration_engine(p_submission_id,b,p_session_id,p_paper_size,p_quantity,p_book_title_line_count,p_book_name_count);END $f$;
CREATE FUNCTION public.calculate_guest_book_binding_cost(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.book_binding_submission_engine('calculate',p_submission_id,b,p_session_id,NULL);END $f$;
CREATE FUNCTION public.get_guest_book_binding_cost_preview(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.book_binding_submission_engine('preview',p_submission_id,b,p_session_id,NULL);END $f$;
CREATE FUNCTION public.proceed_guest_book_binding_submission(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.book_binding_submission_engine('proceed',p_submission_id,b,p_session_id,NULL);END $f$;

REVOKE ALL ON FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb) TO swiftpress_function_owner;
REVOKE ALL ON FUNCTION public.get_guest_book_binding_configuration(uuid,text,uuid),public.set_guest_book_binding_configuration(uuid,text,uuid,public.paper_size,integer,smallint,smallint),public.calculate_guest_book_binding_cost(uuid,text,uuid),public.get_guest_book_binding_cost_preview(uuid,text,uuid),public.proceed_guest_book_binding_submission(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_book_binding_configuration(uuid,text,uuid),public.set_guest_book_binding_configuration(uuid,text,uuid,public.paper_size,integer,smallint,smallint),public.calculate_guest_book_binding_cost(uuid,text,uuid),public.get_guest_book_binding_cost_preview(uuid,text,uuid),public.proceed_guest_book_binding_submission(uuid,text,uuid) TO service_role;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_guest_book_binding_configuration(uuid,text,uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.set_guest_book_binding_configuration(uuid,text,uuid,public.paper_size,integer,smallint,smallint) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.calculate_guest_book_binding_cost(uuid,text,uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_guest_book_binding_cost_preview(uuid,text,uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.proceed_guest_book_binding_submission(uuid,text,uuid) OWNER TO swiftpress_function_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

-- Final contract source reconciled from 20260906181000_complete_book_binding_engine_submission_read.sql

-- The Guest-only engine selects an order_submissions row into the canonical
-- table row type. Complete that row-shaped read without granting broad SELECT.
GRANT SELECT (photo_option_id, photo_material, colored_paper_stock)
ON public.order_submissions
TO swiftpress_function_owner;

-- Final contract source reconciled from 20260906182000_align_book_binding_engine_owner.sql

-- The frozen Book Binding commercial routines were isolated under this
-- least-privilege owner after their original migration.  Keep the shared
-- engine on that same established authority rather than restoring grants to
-- the broader historical function owner.
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO swiftpress_function_owner
WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
ALTER FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)
OWNER TO swiftpress_registered_order_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

DROP POLICY order_submissions_book_binding_engine_all
ON public.order_submissions;
CREATE POLICY order_submissions_book_binding_engine_all
ON public.order_submissions FOR ALL TO swiftpress_registered_order_owner
USING (service_code='book_binding' AND order_type='walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL
  AND expires_at>pg_catalog.clock_timestamp() AND status IN ('draft','payment_pending'))
WITH CHECK (service_code='book_binding' AND order_type='walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL
  AND expires_at>pg_catalog.clock_timestamp() AND status IN ('draft','payment_pending'));

DROP POLICY order_files_book_binding_engine_select
ON public.order_files;
CREATE POLICY order_files_book_binding_engine_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions s
  WHERE s.id = order_files.submission_id
    AND s.service_code = 'book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id IS NOT NULL AND s.branch_locked_at IS NOT NULL
    AND s.expires_at>pg_catalog.clock_timestamp()
));

DROP POLICY file_analyses_book_binding_engine_select
ON public.file_analyses;
CREATE POLICY file_analyses_book_binding_engine_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (service_code='book_binding' AND EXISTS (
  SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=file_analyses.file_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
));

DROP POLICY submission_cost_items_book_binding_engine_all
ON public.submission_cost_items;
CREATE POLICY submission_cost_items_book_binding_engine_all
ON public.submission_cost_items FOR ALL TO swiftpress_registered_order_owner
USING (service_code='book_binding' AND EXISTS (SELECT 1 FROM public.order_submissions s
  WHERE s.id=submission_cost_items.submission_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.branch_locked_at IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.status IN ('draft','payment_pending')))
WITH CHECK (service_code='book_binding' AND EXISTS (SELECT 1 FROM public.order_submissions s
  WHERE s.id=submission_cost_items.submission_id AND s.service_code='book_binding'
    AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.branch_locked_at IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.status IN ('draft','payment_pending')));

-- Final contract source reconciled from 20260906183000_restore_guest_wrapper_engine_execute.sql

-- Ownership transfer removes the former owner's implicit execution right.
-- Restore only the internal call needed by the Guest server wrappers.
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_registered_order_owner;
GRANT EXECUTE
ON FUNCTION public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)
TO swiftpress_function_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

-- Final contract source reconciled from 20260906184000_preserve_book_binding_configuration_contract.sql

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;
SET ROLE swiftpress_registered_order_owner;

-- Keep the configuration read path STABLE and retain the original readiness
-- contract (valid completed file-level analysis; fingerprinting is enforced by
-- costing/Proceed, not by the configuration screen).
CREATE FUNCTION public.book_binding_configuration_engine(
  p_submission_id uuid,
  p_guest_branch_id uuid DEFAULT NULL,
  p_guest_session_id uuid DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $f$
DECLARE v_submission public.order_submissions%ROWTYPE;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine input is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.* INTO v_submission FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='book_binding' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
    AND s.branch_id=p_guest_branch_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable' USING ERRCODE='P0002'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
      WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND f.order_id IS NULL
        AND f.validation_status='valid' AND f.page_count>0 AND a.service_code='book_binding'
        AND a.status='completed' AND a.total_pages=f.page_count)
     OR EXISTS(SELECT 1 FROM public.order_files f LEFT JOIN public.file_analyses a
        ON a.file_id=f.id AND a.service_code='book_binding'
      WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
        AND (f.order_id IS NOT NULL OR f.validation_status<>'valid' OR f.page_count IS NULL
          OR a.id IS NULL OR a.status<>'completed' OR a.total_pages<>f.page_count)) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete' USING ERRCODE='55000';
  END IF;
  RETURN jsonb_build_object('submission_id',v_submission.id,'service_code','book_binding',
    'paper_size',v_submission.paper_size,'quantity',v_submission.quantity,
    'book_title_line_count',v_submission.book_title_line_count,'book_name_count',v_submission.book_name_count);
END $f$;

CREATE FUNCTION public.set_book_binding_configuration_engine(
  p_submission_id uuid,p_guest_branch_id uuid,p_guest_session_id uuid,
  p_paper_size public.paper_size,p_quantity integer,
  p_book_title_line_count smallint,p_book_name_count smallint
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $f$
DECLARE v_id uuid;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL
     OR p_paper_size IS NULL OR p_quantity IS NULL OR p_quantity<=0
     OR p_book_title_line_count IS NULL OR p_book_title_line_count<0
     OR p_book_name_count IS NULL OR p_book_name_count<0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.id INTO v_id FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='book_binding' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
    AND s.branch_id=p_guest_branch_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.book_binding_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity,
    book_title_line_count=p_book_title_line_count,book_name_count=p_book_name_count
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding configuration changed concurrently and is unavailable' USING ERRCODE='55000'; END IF;
  RETURN public.book_binding_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END $f$;

REVOKE ALL ON FUNCTION public.book_binding_configuration_engine(uuid,uuid,uuid),public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.book_binding_configuration_engine(uuid,uuid,uuid),public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint) TO swiftpress_function_owner;
RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;

-- Final contract source reconciled from 20260906187000_remove_superseded_book_binding_engine_read.sql

-- Migration 1820 aligned the engine with the established commercial owner,
-- so the temporary row-shape read completed in Migration 1810 is no longer
-- required by swiftpress_function_owner.
REVOKE SELECT (photo_option_id, photo_material, colored_paper_stock)
ON public.order_submissions
FROM swiftpress_function_owner;

-- Final contract source reconciled from 20260906192000_create_actor_neutral_bw_configuration.sql

CREATE POLICY order_submissions_bw_configuration_engine_all
ON public.order_submissions FOR ALL TO swiftpress_registered_order_owner
USING(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp())
WITH CHECK(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp());
CREATE POLICY order_files_bw_configuration_engine_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_analyses_bw_configuration_engine_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(service_code='bw_print' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=file_analyses.file_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_page_analyses_bw_configuration_engine_select
ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id WHERE a.id=file_page_analyses.file_analysis_id AND a.service_code='bw_print' AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_finishing_items_bw_configuration_engine_all
ON public.submission_finishing_items FOR ALL TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()))
WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_bw_print_configuration_engine(p_submission_id uuid,p_guest_branch_id uuid,p_guest_session_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_result jsonb;v_files integer;v_ready integer;
BEGIN
 IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'quantity',s.quantity,
  'finishing_items',COALESCE((SELECT jsonb_agg(jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.finishing_code,i.target_file_id,i.target_page_number) FROM public.submission_finishing_items i WHERE i.submission_id=s.id),'[]'::jsonb),
  'files',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
 INTO v_result FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
 AND s.branch_id=p_guest_branch_id;
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002';END IF;
 SELECT count(*),count(*)FILTER(WHERE f.order_id IS NULL AND f.validation_status='valid' AND f.page_count>0 AND a.id IS NOT NULL AND a.status='completed' AND a.total_pages=f.page_count AND (SELECT count(*) FROM public.file_page_analyses p WHERE p.file_analysis_id=a.id)=f.page_count)
 INTO v_files,v_ready FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id AND a.service_code='bw_print' WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
 IF v_files=0 OR v_ready<>v_files THEN RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';END IF;
 RETURN v_result;
END $f$;

CREATE FUNCTION public.set_bw_print_configuration_engine(p_submission_id uuid,p_guest_branch_id uuid,p_guest_session_id uuid,p_paper_size public.paper_size,p_quantity integer,p_finishing_code text,p_folder_quantity integer,p_lamination_targets jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_id uuid;v_count integer;v_distinct integer;
BEGIN
 IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL OR p_paper_size IS NULL OR p_paper_size NOT IN('short','a4','long')OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none','staple','folder','lamination')OR jsonb_typeof(p_lamination_targets)<>'array' THEN RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';END IF;
 IF(p_finishing_code='folder' AND(p_folder_quantity IS NULL OR p_folder_quantity<=0))OR(p_finishing_code<>'folder' AND p_folder_quantity IS NOT NULL)OR(p_finishing_code='lamination' AND jsonb_array_length(p_lamination_targets)=0)OR(p_finishing_code<>'lamination' AND jsonb_array_length(p_lamination_targets)<>0)THEN RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';END IF;
 SELECT s.id INTO v_id FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
 AND s.branch_id=p_guest_branch_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002';END IF;
 PERFORM public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
 IF p_finishing_code='lamination' THEN
  SELECT count(*),count(DISTINCT(t.file_id,t.page_number))INTO v_count,v_distinct FROM jsonb_to_recordset(p_lamination_targets)t(file_id uuid,page_number integer,quantity integer);
  IF v_count<>jsonb_array_length(p_lamination_targets)OR v_distinct<>v_count OR EXISTS(SELECT 1 FROM jsonb_to_recordset(p_lamination_targets)t(file_id uuid,page_number integer,quantity integer)LEFT JOIN public.order_files f ON f.id=t.file_id AND f.submission_id=v_id AND f.deleted_at IS NULL LEFT JOIN public.file_analyses a ON a.file_id=f.id AND a.service_code='bw_print' LEFT JOIN public.file_page_analyses p ON p.file_analysis_id=a.id AND p.page_number=t.page_number WHERE f.id IS NULL OR p.id IS NULL OR t.quantity<1 OR t.quantity>p_quantity OR p.analysis_payload->>'is_blank'='true')THEN RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';END IF;
 END IF;
 DELETE FROM public.submission_finishing_items WHERE submission_id=v_id;
 IF p_finishing_code='staple'THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)VALUES(v_id,'staple',p_quantity);
 ELSIF p_finishing_code='folder'THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)VALUES(v_id,'folder',p_folder_quantity);
 ELSIF p_finishing_code='lamination'THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)SELECT v_id,'lamination',t.quantity,t.file_id,t.page_number FROM jsonb_to_recordset(p_lamination_targets)t(file_id uuid,page_number integer,quantity integer);END IF;
 UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration changed concurrently' USING ERRCODE='40001';END IF;
 RETURN public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END $f$;

REVOKE ALL ON FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid),public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb)FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid),public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb)TO swiftpress_function_owner;
RESET ROLE;

SET ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_guest_bw_print_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid)RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_bw_print_configuration_engine(p_submission_id,b,p_session_id);END $f$;
CREATE FUNCTION public.set_guest_bw_print_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid,p_paper_size public.paper_size,p_quantity integer,p_finishing_code text,p_folder_quantity integer,p_lamination_targets jsonb)RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;BEGIN RETURN public.set_bw_print_configuration_engine(p_submission_id,b,p_session_id,p_paper_size,p_quantity,p_finishing_code,p_folder_quantity,p_lamination_targets);EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM='SwiftPress B&W Lamination targets are invalid'THEN RAISE EXCEPTION 'SwiftPress B&W Lamination targets must be printable pages' USING ERRCODE='22023';END IF;RAISE;END;END $f$;
REVOKE ALL ON FUNCTION public.get_guest_bw_print_configuration(uuid,text,uuid),public.set_guest_bw_print_configuration(uuid,text,uuid,public.paper_size,integer,text,integer,jsonb)FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_bw_print_configuration(uuid,text,uuid),public.set_guest_bw_print_configuration(uuid,text,uuid,public.paper_size,integer,text,integer,jsonb)TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;REVOKE swiftpress_customer_configuration_owner FROM postgres;REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906193000_align_bw_configuration_engine_owner.sql

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;
GRANT swiftpress_customer_configuration_owner TO swiftpress_registered_order_owner WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_registered_order_owner;
ALTER FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid) OWNER TO swiftpress_customer_configuration_owner;
ALTER FUNCTION public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb) OWNER TO swiftpress_customer_configuration_owner;
RESET ROLE;
REVOKE swiftpress_customer_configuration_owner FROM swiftpress_registered_order_owner;

DROP POLICY order_submissions_bw_configuration_engine_all ON public.order_submissions;
CREATE POLICY order_submissions_bw_configuration_engine_all ON public.order_submissions FOR ALL TO swiftpress_customer_configuration_owner USING(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp())WITH CHECK(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp());
DROP POLICY order_files_bw_configuration_engine_select ON public.order_files;
CREATE POLICY order_files_bw_configuration_engine_select ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
DROP POLICY file_analyses_bw_configuration_engine_select ON public.file_analyses;
CREATE POLICY file_analyses_bw_configuration_engine_select ON public.file_analyses FOR SELECT TO swiftpress_customer_configuration_owner USING(service_code='bw_print' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=file_analyses.file_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
DROP POLICY file_page_analyses_bw_configuration_engine_select ON public.file_page_analyses;
CREATE POLICY file_page_analyses_bw_configuration_engine_select ON public.file_page_analyses FOR SELECT TO swiftpress_customer_configuration_owner USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id WHERE a.id=file_page_analyses.file_analysis_id AND a.service_code='bw_print' AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
DROP POLICY submission_finishing_items_bw_configuration_engine_all ON public.submission_finishing_items;
CREATE POLICY submission_finishing_items_bw_configuration_engine_all ON public.submission_finishing_items FOR ALL TO swiftpress_customer_configuration_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()))WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));

SET ROLE swiftpress_customer_configuration_owner;
GRANT EXECUTE ON FUNCTION public.get_bw_print_configuration_engine(uuid,uuid,uuid),public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb)TO swiftpress_function_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;REVOKE swiftpress_customer_configuration_owner FROM postgres;REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906194000_complete_bw_configuration_guest_expiry_read.sql

GRANT SELECT (expires_at) ON public.order_submissions TO swiftpress_customer_configuration_owner;

-- Final contract source reconciled from 20260906195000_complete_bw_configuration_analysis_reads.sql

GRANT SELECT(id,submission_id,order_id,file_sequence,original_file_name,page_count,validation_status,deleted_at)ON public.order_files TO swiftpress_customer_configuration_owner;
GRANT SELECT(id,file_id,service_code,status,total_pages)ON public.file_analyses TO swiftpress_customer_configuration_owner;
GRANT SELECT(id,file_analysis_id,page_number,analysis_payload)ON public.file_page_analyses TO swiftpress_customer_configuration_owner;

-- Final contract source reconciled from 20260906200000_create_actor_neutral_bw_cost_and_proceed.sql

CREATE POLICY order_submissions_bw_cost_engine_all ON public.order_submissions FOR ALL TO swiftpress_registered_order_owner
USING(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending'))
WITH CHECK(service_code='bw_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending'));
CREATE POLICY order_files_bw_cost_engine_select ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_analyses_bw_cost_engine_select ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(service_code='bw_print' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=file_analyses.file_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_page_analyses_bw_cost_engine_select ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id WHERE a.id=file_page_analyses.file_analysis_id AND a.service_code='bw_print' AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_finishing_items_bw_cost_engine_select ON public.submission_finishing_items FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_cost_items_bw_engine_all ON public.submission_cost_items FOR ALL TO swiftpress_registered_order_owner
USING(service_code='bw_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending')))
WITH CHECK(service_code='bw_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='bw_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending')));
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_function_owner;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_bw_print_cost_preview_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id',submission_record.id,'status',submission_record.status,
    'is_locked',submission_record.configuration_locked_at IS NOT NULL,
    'branch',pg_catalog.jsonb_build_object('id',branch_record.id,'name',branch_record.name,'address',branch_record.address),
    'service',pg_catalog.jsonb_build_object('code',service_record.code,'display_name',service_record.display_name),
    'paper_size',submission_record.paper_size,'quantity',submission_record.quantity,
    'total_pages',submission_record.total_pages,'uses_provisional_configuration',submission_record.uses_provisional_configuration,
    'calculation_snapshot',submission_record.calculation_snapshot,
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,
      'mime_type',file_record.mime_type,'page_count',file_record.page_count,'has_preview',file_record.preview_object_path IS NOT NULL
    ) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record
      WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb),
    'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id)
      FROM public.submission_finishing_items AS finishing_record WHERE finishing_record.submission_id=submission_record.id),'[]'::jsonb),
    'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',cost_record.id,'item_type',cost_record.item_type,'description',cost_record.description,
      'quantity',cost_record.quantity,'unit_amount',cost_record.unit_amount,'line_amount',cost_record.line_amount,
      'is_provisional_snapshot',cost_record.is_provisional_snapshot,'metadata',cost_record.metadata
    ) ORDER BY cost_record.id) FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id=submission_record.id),'[]'::jsonb),
    'subtotal_amount',submission_record.subtotal_amount,'finishing_amount',submission_record.finishing_amount,
    'total_amount',submission_record.total_amount
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record ON branch_record.id=submission_record.branch_id
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE submission_record.id=p_submission_id AND submission_record.service_code='bw_print'
    AND submission_record.customer_id IS NULL
    AND submission_record.order_type='walk_in'
    AND submission_record.guest_session_id=p_guest_session_id
    AND submission_record.branch_id=p_guest_branch_id
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
    AND submission_record.status IN ('draft','payment_pending')
    AND submission_record.total_pages IS NOT NULL AND submission_record.total_amount>0
    AND submission_record.calculation_snapshot<>'{}'::jsonb;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W preview is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.calculate_bw_print_cost_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_file_count integer;
  v_active_file_count integer;
  v_total_pages integer;
  v_evidence_page_count integer;
  v_page_subtotal numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files_snapshot jsonb;
  v_page_work jsonb;
  v_pages_snapshot jsonb;
  v_finishing_snapshot jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_description text;
  v_visual_tier_code text;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity <= 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.sum(file_record.page_count) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )
  INTO v_file_count, v_active_file_count, v_total_pages, v_files_snapshot
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'bw_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count IS NULL OR v_file_count = 0
     OR v_file_count <> v_active_file_count
     OR v_total_pages IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      page_record.black_coverage_pct IS NULL
      OR page_record.analysis_payload->>'algorithm_version'
        IS DISTINCT FROM 'bw-printable-visual-v8'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')
        IS DISTINCT FROM 'boolean'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only')
        IS DISTINCT FROM 'boolean'
      OR page_record.analysis_payload->>'visual_content_state'
        NOT IN ('DETECTED', 'NOT_DETECTED')
      OR page_record.analysis_payload->>'logo_state'
        NOT IN ('DETECTED', 'NOT_DETECTED', 'UNCERTAIN')
      OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (
        page_record.analysis_payload->>'logo_state' = 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <= 0
      )
      OR (
        page_record.analysis_payload->>'logo_state' <> 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'true'
        AND (
          tier_record.tier_code <> 'bw_blank'
          OR tier_record.trigger_type <> 'blank_content'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
          OR page_record.analysis_payload->>'visual_only' <> 'false'
          OR page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          OR page_record.analysis_payload->>'logo_state' <> 'NOT_DETECTED'
        )
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'false'
        AND (
          tier_record.tier_code NOT IN ('bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole')
          OR tier_record.trigger_type <> 'percentage_range'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
            NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'true'
        AND (
          page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'false'
        AND CASE
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 8.57 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 13.29 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'QUARTER_VISUAL'
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 19.95 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'MEDIUM_VISUAL'
          ELSE
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'WHOLE_VISUAL'
        END
      )
    ), false),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'coverage_tier_id', page_record.coverage_tier_id,
        'tier_code_snapshot', page_record.tier_code_snapshot,
        'tier_name_snapshot', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number
      ) ORDER BY file_record.file_sequence, page_record.page_number
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number,
        'tier_code', page_record.tier_code_snapshot,
        'tier_name', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_evidence_page_count, v_invalid_evidence, v_page_work, v_pages_snapshot
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'bw_print'
   AND analysis_record.status = 'completed'
   AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
   AND file_record.order_id IS NULL
   AND file_record.deleted_at IS NULL
   AND file_record.validation_status = 'valid'
   AND file_record.sha256_hex IS NOT NULL
  JOIN public.coverage_tiers AS tier_record
    ON tier_record.id = page_record.coverage_tier_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_evidence_page_count IS DISTINCT FROM v_total_pages OR v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 pricing evidence is incomplete or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      coverage_tier_id uuid,
      tier_code_snapshot text,
      tier_name_snapshot text,
      black_coverage_pct numeric,
      analysis_payload jsonb,
      original_file_name text,
      file_sequence integer,
      page_number integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'is_blank' = 'true' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code = 'bw_blank'
        AND tier_record.trigger_type = 'blank_content';

      IF NOT FOUND OR v_rate.amount <> 0 THEN
        RAISE EXCEPTION 'SwiftPress B&W Blank rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - Blank', v_page.original_file_name, v_page.page_number
      );
    ELSE
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code IN ('bw_minimum','bw_quarter','bw_half','bw_whole');

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W base price rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name, v_page.page_number, v_page.tier_name_snapshot
      );
    END IF;

    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
      v_description, v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.tier_code_snapshot,
        'coverage_pct', (v_page.analysis_payload->>'commercial_coverage_pct')::numeric,
        'coverage_basis', CASE
          WHEN v_page.analysis_payload->>'is_blank' = 'true' THEN 'blank'
          WHEN v_page.analysis_payload->>'visual_only' = 'true' THEN 'visual_only'
          ELSE 'text'
        END,
        'file_sequence', v_page.file_sequence,
        'page_number', v_page.page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code := CASE v_page.analysis_payload->>'visual_surcharge_tier'
        WHEN 'QUARTER_VISUAL' THEN 'bw_visual_quarter'
        WHEN 'MEDIUM_VISUAL' THEN 'bw_visual_medium'
        WHEN 'WHOLE_VISUAL' THEN 'bw_visual_whole'
        ELSE NULL
      END;

      IF v_visual_tier_code IS NULL THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge classification is invalid'
          USING ERRCODE = '55000';
      END IF;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = v_visual_tier_code
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          '%s - Page %s - %s surcharge',
          v_page.original_file_name,
          v_page.page_number,
          CASE v_visual_tier_code
            WHEN 'bw_visual_quarter' THEN 'Quarter visual'
            WHEN 'bw_visual_medium' THEN 'Medium visual'
            ELSE 'Whole visual'
          END
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'visual_content',
          'visual_tier', v_page.analysis_payload->>'visual_surcharge_tier',
          'coverage_pct', (v_page.analysis_payload->>'visual_content_union_pct')::numeric
        )
      );
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = 'bw_logo'
        AND tier_record.is_active;

      IF NOT FOUND OR v_rate.amount <> 2.00 THEN
        RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          '%s - Page %s - Logo', v_page.original_file_name, v_page.page_number
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'logo',
          'coverage_pct', (v_page.analysis_payload->>'logo_coverage_pct')::numeric
        )
      );
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id = p_submission_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code = finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable'
      USING ERRCODE = '55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*, rate_record.id AS rate_id,
      rate_record.amount, rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_record.finishing_code
     AND rate_record.is_active
    WHERE finishing_record.submission_id = p_submission_id
    ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'bw_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'), 0),
    COALESCE(pg_catalog.sum(line_amount) FILTER (
      WHERE item_type IN ('staple', 'folder', 'lamination')
    ), 0)
  INTO v_page_subtotal, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
    ),
    '[]'::jsonb
  )
  INTO v_finishing_snapshot
  FROM public.submission_finishing_items AS finishing_record
  WHERE finishing_record.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_total_pages,
      subtotal_amount = v_page_subtotal,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_subtotal + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version',4,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'bw_print',
        'algorithm_version', 'bw-printable-visual-v8',
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'copies', v_submission.quantity,
        'total_pages_per_copy', v_total_pages,
        'files', v_files_snapshot,
        'page_analyses', v_pages_snapshot,
        'finishing_items', v_finishing_snapshot,
        'subtotal_amount', v_page_subtotal,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_subtotal + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_bw_print_cost_preview_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);
END;
$function$;

CREATE FUNCTION public.proceed_bw_print_submission_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_locked_at timestamptz;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_bw_print_cost_preview_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_cost_preview :=
    public.calculate_bw_print_cost_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);

  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'bw_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_cost_preview->'calculation_snapshot'->>'version' IS DISTINCT FROM '4'
     OR v_cost_preview->'calculation_snapshot'->>'service_code' IS DISTINCT FROM 'bw_print'
     OR v_cost_preview->'calculation_snapshot'->>'algorithm_version'
       IS DISTINCT FROM 'bw-printable-visual-v8'
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid) TO swiftpress_function_owner;

SET ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_guest_bw_print_cost_preview(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_context jsonb; BEGIN v_context:=public.validate_guest_access_token(p_session_id,p_access_token); RETURN public.get_bw_print_cost_preview_engine(p_submission_id,NULL,p_session_id,(v_context->>'branch_id')::uuid); END; $function$;
CREATE FUNCTION public.calculate_guest_bw_print_cost(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $function$
DECLARE v_context jsonb; BEGIN v_context:=public.validate_guest_access_token(p_session_id,p_access_token); RETURN public.calculate_bw_print_cost_engine(p_submission_id,NULL,p_session_id,(v_context->>'branch_id')::uuid); END; $function$;
CREATE FUNCTION public.proceed_guest_bw_print_submission(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $function$
DECLARE v_context jsonb; BEGIN v_context:=public.validate_guest_access_token(p_session_id,p_access_token); RETURN public.proceed_bw_print_submission_engine(p_submission_id,NULL,p_session_id,(v_context->>'branch_id')::uuid); END; $function$;
REVOKE ALL ON FUNCTION public.get_guest_bw_print_cost_preview(uuid,text,uuid),public.calculate_guest_bw_print_cost(uuid,text,uuid),public.proceed_guest_bw_print_submission(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_bw_print_cost_preview(uuid,text,uuid),public.calculate_guest_bw_print_cost(uuid,text,uuid),public.proceed_guest_bw_print_submission(uuid,text,uuid) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906201000_create_guest_bw_analysis_detail_read.sql

GRANT SELECT (branch_id)
ON public.order_submissions
TO swiftpress_file_analysis_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.get_guest_bw_print_analysis_results(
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
  v_guest_context jsonb;
  v_guest_branch_id uuid;
  v_file_count integer;
  v_invalid boolean;
  v_files jsonb;
BEGIN
  v_guest_context :=
    public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_guest_context->>'branch_id')::uuid;

  PERFORM 1
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'bw_print'
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.branch_id = v_guest_branch_id
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest B&W analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      file_record.validation_status IS DISTINCT FROM 'valid'
      OR file_record.page_count IS NULL
      OR file_record.page_count <= 0
      OR (
        SELECT pg_catalog.count(*)
        FROM public.file_analyses AS analysis_count
        WHERE analysis_count.file_id = file_record.id
          AND analysis_count.service_code = 'bw_print'
      ) <> 1
      OR analysis_record.id IS NULL
      OR analysis_record.status IS DISTINCT FROM 'completed'
      OR analysis_record.engine_version IS NULL
      OR pg_catalog.btrim(analysis_record.engine_version) = ''
      OR analysis_record.total_pages IS DISTINCT FROM file_record.page_count
      OR analysis_record.summary->>'algorithm_version'
        IS DISTINCT FROM 'bw-printable-visual-v8'
      OR (
        SELECT pg_catalog.count(*)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) <> analysis_record.total_pages
      OR (
        SELECT pg_catalog.min(page_count.page_number)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) IS DISTINCT FROM 1
      OR (
        SELECT pg_catalog.max(page_count.page_number)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) IS DISTINCT FROM analysis_record.total_pages
      OR EXISTS (
        SELECT 1
        FROM public.file_page_analyses AS page_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = page_record.coverage_tier_id
        WHERE page_record.file_analysis_id = analysis_record.id
          AND (
            page_record.black_coverage_pct IS NULL
            OR page_record.analysis_payload->>'algorithm_version'
              IS DISTINCT FROM 'bw-printable-visual-v8'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'is_blank'
            ) IS DISTINCT FROM 'boolean'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'commercial_coverage_pct'
            ) IS DISTINCT FROM 'number'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'visual_content_union_pct'
            ) IS DISTINCT FROM 'number'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'visual_only'
            ) IS DISTINCT FROM 'boolean'
            OR page_record.analysis_payload->>'visual_content_state'
              NOT IN ('DETECTED', 'NOT_DETECTED')
            OR page_record.analysis_payload->>'logo_state'
              NOT IN ('DETECTED', 'NOT_DETECTED', 'UNCERTAIN')
            OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
              NOT BETWEEN 0 AND 100
            OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric
              NOT BETWEEN 0 AND 100
            OR (
              page_record.analysis_payload->>'is_blank' = 'true'
              AND (
                tier_record.tier_code <> 'bw_blank'
                OR tier_record.trigger_type <> 'blank_content'
                OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> 0
                OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric <> 0
                OR page_record.analysis_payload->>'visual_only' <> 'false'
                OR page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
                OR page_record.analysis_payload->>'logo_state' <> 'NOT_DETECTED'
              )
            )
            OR (
              page_record.analysis_payload->>'is_blank' = 'false'
              AND (
                tier_record.tier_code NOT IN (
                  'bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole'
                )
                OR tier_record.trigger_type <> 'percentage_range'
                OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
                  NOT BETWEEN tier_record.minimum_coverage_pct
                      AND tier_record.maximum_coverage_pct
              )
            )
          )
      )
    ), false)
  INTO v_file_count, v_invalid
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'bw_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_invalid THEN
    RAISE EXCEPTION 'SwiftPress Guest B&W analysis results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'file_id', file_record.id,
      'file_sequence', file_record.file_sequence,
      'original_file_name', file_record.original_file_name,
      'validation_status', file_record.validation_status,
      'analysis', pg_catalog.jsonb_build_object(
        'status', analysis_record.status,
        'total_pages', analysis_record.total_pages,
        'pages', COALESCE((
          SELECT pg_catalog.jsonb_agg(
            pg_catalog.jsonb_build_object(
              'page_number', page_record.page_number,
              'tier_code_snapshot', page_record.tier_code_snapshot,
              'tier_name_snapshot', page_record.tier_name_snapshot,
              'has_graphic', page_record.has_graphic,
              'black_coverage_pct', page_record.black_coverage_pct,
              'is_blank', page_record.analysis_payload->'is_blank',
              'commercial_coverage_pct',
                page_record.analysis_payload->'commercial_coverage_pct',
              'visual_content_state',
                page_record.analysis_payload->>'visual_content_state',
              'visual_content_union_pct',
                page_record.analysis_payload->'visual_content_union_pct',
              'visual_only', page_record.analysis_payload->'visual_only',
              'logo_state', page_record.analysis_payload->>'logo_state'
            )
            ORDER BY page_record.page_number
          )
          FROM public.file_page_analyses AS page_record
          WHERE page_record.file_analysis_id = analysis_record.id
        ), '[]'::jsonb)
      )
    )
    ORDER BY file_record.file_sequence
  )
  INTO v_files
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'bw_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', p_submission_id,
    'service_code', 'bw_print',
    'files', COALESCE(v_files, '[]'::jsonb)
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_guest_bw_print_analysis_results(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_guest_bw_print_analysis_results(uuid,text,uuid)
TO service_role;

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

-- Final contract source reconciled from 20260906202000_create_guest_colored_analysis_detail_read.sql

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.get_guest_colored_print_analysis_results(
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
  v_guest_context jsonb;
  v_guest_branch_id uuid;
  v_file_count integer;
  v_invalid boolean;
  v_files jsonb;
BEGIN
  v_guest_context :=
    public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_guest_context->>'branch_id')::uuid;

  PERFORM 1
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.branch_id = v_guest_branch_id
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest Colored analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      file_record.validation_status IS DISTINCT FROM 'valid'
      OR file_record.page_count IS NULL
      OR file_record.page_count <= 0
      OR (
        SELECT pg_catalog.count(*)
        FROM public.file_analyses AS analysis_count
        WHERE analysis_count.file_id = file_record.id
          AND analysis_count.service_code = 'colored_print'
      ) <> 1
      OR analysis_record.id IS NULL
      OR analysis_record.status IS DISTINCT FROM 'completed'
      OR analysis_record.engine_version IS NULL
      OR pg_catalog.btrim(analysis_record.engine_version) = ''
      OR analysis_record.total_pages IS DISTINCT FROM file_record.page_count
      OR analysis_record.summary->>'algorithm_version'
        IS DISTINCT FROM 'colored-printable-color-v5'
      OR (
        SELECT pg_catalog.count(*)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) <> analysis_record.total_pages
      OR (
        SELECT pg_catalog.count(DISTINCT page_count.page_number)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) <> analysis_record.total_pages
      OR (
        SELECT pg_catalog.min(page_count.page_number)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) IS DISTINCT FROM 1
      OR (
        SELECT pg_catalog.max(page_count.page_number)
        FROM public.file_page_analyses AS page_count
        WHERE page_count.file_analysis_id = analysis_record.id
      ) IS DISTINCT FROM analysis_record.total_pages
      OR EXISTS (
        SELECT 1
        FROM public.file_page_analyses AS page_record
        WHERE page_record.file_analysis_id = analysis_record.id
          AND (
            page_record.analysis_payload->>'algorithm_version'
              IS DISTINCT FROM 'colored-printable-color-v5'
            OR page_record.analysis_payload->>'page_classification'
              NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
            OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
            OR page_record.coverage_tier_id IS NULL
            OR page_record.black_coverage_pct IS NULL
            OR page_record.colored_coverage_pct IS NULL
            OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
            OR page_record.colored_pricing_coverage_pct IS NULL
            OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'is_blank'
            ) IS DISTINCT FROM 'boolean'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'commercial_coverage_pct'
            ) IS DISTINCT FROM 'number'
            OR pg_catalog.jsonb_typeof(
              page_record.analysis_payload->'colored_pricing_coverage_pct'
            ) IS DISTINCT FROM 'number'
            OR (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
              IS DISTINCT FROM page_record.colored_pricing_coverage_pct
            OR page_record.analysis_payload->>'color_detection_state'
              NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
            OR page_record.analysis_payload->>'pricing_family'
              IS DISTINCT FROM CASE
                page_record.analysis_payload->>'page_classification'
                WHEN 'BLANK' THEN 'blank'
                WHEN 'MONOCHROME' THEN 'bw'
                ELSE 'colored'
              END
            OR (
              page_record.analysis_payload->>'page_classification' = 'BLANK'
              AND (
                page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'true'
                OR page_record.colored_pricing_coverage_pct <> 0
              )
            )
            OR (
              page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
              AND (
                page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
                OR page_record.analysis_payload->>'color_detection_state'
                  IS DISTINCT FROM 'NOT_DETECTED'
                OR page_record.colored_pricing_coverage_pct <> 0
              )
            )
            OR (
              page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
              AND (
                page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
                OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
                OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
                OR page_record.analysis_payload->>'logo_state'
                  IS DISTINCT FROM 'NOT_DETECTED'
                OR page_record.analysis_payload->>'visual_only'
                  IS DISTINCT FROM 'false'
              )
            )
          )
      )
    ), false)
  INTO v_file_count, v_invalid
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'colored_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_invalid THEN
    RAISE EXCEPTION 'SwiftPress Guest Colored analysis results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'file_id', file_record.id,
      'file_sequence', file_record.file_sequence,
      'original_file_name', file_record.original_file_name,
      'validation_status', file_record.validation_status,
      'analysis', pg_catalog.jsonb_build_object(
        'status', analysis_record.status,
        'total_pages', analysis_record.total_pages,
        'pages', COALESCE((
          SELECT pg_catalog.jsonb_agg(
            pg_catalog.jsonb_build_object(
              'page_number', page_record.page_number,
              'tier_code_snapshot', page_record.tier_code_snapshot,
              'tier_name_snapshot', page_record.tier_name_snapshot,
              'has_graphic', page_record.has_graphic,
              'black_coverage_pct', page_record.black_coverage_pct,
              'colored_pricing_coverage_pct',
                page_record.colored_pricing_coverage_pct,
              'is_blank', page_record.analysis_payload->'is_blank',
              'page_classification',
                page_record.analysis_payload->>'page_classification',
              'commercial_coverage_pct',
                page_record.analysis_payload->'commercial_coverage_pct',
              'pricing_family',
                page_record.analysis_payload->>'pricing_family'
            )
            ORDER BY page_record.page_number
          )
          FROM public.file_page_analyses AS page_record
          WHERE page_record.file_analysis_id = analysis_record.id
        ), '[]'::jsonb)
      )
    )
    ORDER BY file_record.file_sequence
  )
  INTO v_files
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'colored_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', p_submission_id,
    'service_code', 'colored_print',
    'files', COALESCE(v_files, '[]'::jsonb)
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
TO service_role;

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

-- Final contract source reconciled from 20260906203000_restore_registered_colored_snapshot_compatibility.sql

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.swiftpress_colored_snapshot_production_counts(p_snapshot jsonb)
RETURNS TABLE(
  source_pages integer,
  printable_pages integer,
  blank_pages integer,
  monochrome_pages integer,
  scanned_pages integer,
  actual_color_pages integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_version integer;
  v_algorithm text;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_scanned integer;
  v_color integer;
BEGIN
  IF pg_catalog.jsonb_typeof(p_snapshot) IS DISTINCT FROM 'object'
     OR p_snapshot->>'version' !~ '^[45]$'
     OR p_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
     OR pg_catalog.jsonb_typeof(p_snapshot->'files') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(p_snapshot->'files') = 0
     OR pg_catalog.jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_items') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'subtotal_amount') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_amount') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'total_amount') IS DISTINCT FROM 'number'
     OR (p_snapshot->>'subtotal_amount')::numeric
          + (p_snapshot->>'finishing_amount')::numeric
          IS DISTINCT FROM (p_snapshot->>'total_amount')::numeric THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  v_version := (p_snapshot->>'version')::integer;
  v_algorithm := p_snapshot->>'algorithm_version';
  IF (v_version = 4 AND v_algorithm IS DISTINCT FROM 'colored-printable-color-v4')
     OR (v_version = 5 AND v_algorithm IS DISTINCT FROM 'colored-printable-color-v5')
     OR (v_version = 4 AND pg_catalog.jsonb_typeof(p_snapshot->'scanned_pages_per_copy') IS DISTINCT FROM 'number') THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  v_source := (p_snapshot->>'source_pages_per_copy')::integer;
  v_printable := (p_snapshot->>'printable_pages_per_copy')::integer;
  v_blank := (p_snapshot->>'blank_pages_skipped_per_copy')::integer;
  v_mono := (p_snapshot->>'monochrome_pages_per_copy')::integer;
  v_scanned := CASE WHEN v_version = 4
    THEN (p_snapshot->>'scanned_pages_per_copy')::integer ELSE 0 END;
  v_color := (p_snapshot->>'actual_color_pages_per_copy')::integer;

  IF v_source <= 0 OR v_printable <= 0 OR v_blank < 0 OR v_mono < 0
     OR v_scanned < 0 OR v_color < 0
     OR v_source <> v_printable + v_blank
     OR v_printable <> v_mono + v_scanned + v_color
     OR pg_catalog.jsonb_array_length(p_snapshot->'page_analyses') <> v_source
     OR (SELECT COALESCE(pg_catalog.sum((f.value->>'canonical_page_count')::integer),0)
         FROM pg_catalog.jsonb_array_elements(p_snapshot->'files') AS f(value)) <> v_source
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'files') AS f(value)
       WHERE (f.value->>'file_id' ~
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
             ) IS DISTINCT FROM true
          OR f.value->>'canonical_artifact_contract' IS DISTINCT FROM '1'
          OR f.value->>'canonical_mime_type' IS DISTINCT FROM 'application/pdf'
          OR (f.value->>'canonical_sha256_hex' ~ '^[0-9a-f]{64}$')
               IS DISTINCT FROM true
          OR (f.value->>'canonical_object_identity_sha256' ~ '^[0-9a-f]{64}$')
               IS DISTINCT FROM true
          OR COALESCE((f.value->>'canonical_page_count')::integer,0) <= 0
     )
     OR EXISTS (
       SELECT 1 FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
       WHERE p.value->'analysis_payload'->>'algorithm_version' IS DISTINCT FROM v_algorithm
          OR p.value->'analysis_payload'->>'page_classification' NOT IN
            ('BLANK','SCANNED','MONOCHROME','ACTUAL_COLOR')
          OR (v_version = 5 AND p.value->'analysis_payload'->>'page_classification' = 'SCANNED')
     )
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'BLANK') <> v_blank
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'MONOCHROME') <> v_mono
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'SCANNED') <> v_scanned
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS p(value)
         WHERE p.value->'analysis_payload'->>'page_classification' = 'ACTUAL_COLOR') <> v_color THEN
    RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
      NULL::integer,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  RETURN QUERY SELECT v_source,v_printable,v_blank,v_mono,v_scanned,v_color;
EXCEPTION WHEN data_exception OR invalid_text_representation OR numeric_value_out_of_range THEN
  RETURN QUERY SELECT NULL::integer,NULL::integer,NULL::integer,
    NULL::integer,NULL::integer,NULL::integer;
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_colored_snapshot_production_counts(jsonb)
FROM PUBLIC,anon,authenticated,service_role;


RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;


-- Final contract source reconciled from 20260906204000_create_actor_neutral_colored_configuration.sql

GRANT SELECT (engine_version)
ON public.file_analyses
TO swiftpress_customer_configuration_owner;

CREATE POLICY order_submissions_colored_configuration_engine_all
ON public.order_submissions FOR ALL TO swiftpress_customer_configuration_owner
USING (service_code='colored_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp())
WITH CHECK (service_code='colored_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp());

CREATE POLICY order_files_colored_configuration_engine_select
ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = order_files.submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type='walk_in' AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
));

CREATE POLICY file_analyses_colored_configuration_engine_select
ON public.file_analyses FOR SELECT TO swiftpress_customer_configuration_owner
USING (service_code='colored_print' AND EXISTS (
  SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=file_analyses.file_id AND s.service_code='colored_print' AND s.order_type='walk_in'
    AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.expires_at>pg_catalog.clock_timestamp()
));

CREATE POLICY file_page_analyses_colored_configuration_engine_select
ON public.file_page_analyses FOR SELECT TO swiftpress_customer_configuration_owner
USING (EXISTS (
  SELECT 1 FROM public.file_analyses AS analysis_record
  JOIN public.order_files f ON f.id=analysis_record.file_id
  JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE analysis_record.id = file_page_analyses.file_analysis_id
    AND analysis_record.service_code = 'colored_print' AND s.service_code='colored_print'
    AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.expires_at>pg_catalog.clock_timestamp()
));

CREATE POLICY submission_finishing_items_colored_configuration_engine_all
ON public.submission_finishing_items FOR ALL TO swiftpress_customer_configuration_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_finishing_items.submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type='walk_in' AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_finishing_items.submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type='walk_in' AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
));

GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner, swiftpress_function_owner;

SET ROLE swiftpress_customer_configuration_owner;

CREATE FUNCTION public.get_colored_print_configuration_engine(
  p_submission_id uuid,
  p_guest_branch_id uuid,
  p_guest_session_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
  v_file_count integer;
  v_ready_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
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
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*),
    pg_catalog.count(*) FILTER (WHERE
      file_record.order_id IS NULL
      AND file_record.validation_status = 'valid'
      AND file_record.page_count > 0
      AND file_record.canonical_sha256_hex IS NOT NULL
      AND analysis_record.id IS NOT NULL
      AND analysis_record.status = 'completed'
      AND analysis_record.engine_version IS NOT NULL
      AND pg_catalog.btrim(analysis_record.engine_version) <> ''
      AND analysis_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
      AND analysis_record.total_pages = file_record.page_count
      AND (SELECT pg_catalog.count(*)
           FROM public.file_page_analyses AS page_record
           WHERE page_record.file_analysis_id = analysis_record.id) = file_record.page_count
      AND NOT EXISTS (
        SELECT 1
        FROM public.file_page_analyses AS page_record
        WHERE page_record.file_analysis_id = analysis_record.id
          AND page_record.analysis_payload ->> 'algorithm_version'
              IS DISTINCT FROM 'colored-printable-color-v5'
      )
    )
  INTO v_file_count, v_ready_count
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'colored_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_ready_count <> v_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.set_colored_print_configuration_engine(
  p_submission_id uuid,
  p_guest_branch_id uuid,
  p_guest_session_id uuid,
  p_paper_size public.paper_size,
  p_paper_stock public.colored_paper_stock,
  p_quantity integer,
  p_finishing_code text,
  p_folder_quantity integer,
  p_lamination_targets jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_distinct_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF p_paper_size IS NULL
     OR p_quantity IS NULL
     OR p_quantity <= 0
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination')
     OR p_lamination_targets IS NULL
     OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array'
     OR (p_paper_stock IS NULL AND p_paper_size NOT IN ('short', 'a4', 'long'))
     OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN ('a4', 'a5')) THEN
    RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF (p_finishing_code = 'folder' AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code <> 'folder' AND p_folder_quantity IS NOT NULL)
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
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.get_colored_print_configuration_engine(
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
          AND analysis_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
         LEFT JOIN public.file_page_analyses AS page_record
           ON page_record.file_analysis_id = analysis_record.id
          AND page_record.page_number = target.page_number
         WHERE file_record.id IS NULL
            OR page_record.id IS NULL
            OR page_record.analysis_payload ->> 'algorithm_version'
                IS DISTINCT FROM 'colored-printable-color-v5'
            OR page_record.analysis_payload ->> 'is_blank' <> 'false'
            OR target.quantity IS NULL
            OR target.quantity < 1
            OR target.quantity > p_quantity
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  DELETE FROM public.submission_finishing_items
  WHERE submission_id = v_submission_id;

  IF p_finishing_code = 'staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES (v_submission_id, 'staple', p_quantity);
  ELSIF p_finishing_code = 'folder' THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES (v_submission_id, 'folder', p_folder_quantity);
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
      USING ERRCODE = '40001';
  END IF;

  RETURN public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_colored_print_configuration_engine(uuid, uuid, uuid),
  public.set_colored_print_configuration_engine(uuid, uuid, uuid, public.paper_size, public.colored_paper_stock, integer, text, integer, jsonb)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_colored_print_configuration_engine(uuid, uuid, uuid),
  public.set_colored_print_configuration_engine(uuid, uuid, uuid, public.paper_size, public.colored_paper_stock, integer, text, integer, jsonb)
TO swiftpress_function_owner;

SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.get_guest_colored_print_configuration(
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
  v_context jsonb;
  v_guest_branch_id uuid;
BEGIN
  v_context := public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_context->>'branch_id')::uuid;
  RETURN public.get_colored_print_configuration_engine(
    p_submission_id, v_guest_branch_id, p_session_id
  );
END;
$function$;

CREATE FUNCTION public.set_guest_colored_print_configuration(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid,
  p_paper_size public.paper_size,
  p_paper_stock public.colored_paper_stock,
  p_quantity integer,
  p_finishing_code text,
  p_folder_quantity integer,
  p_lamination_targets jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_context jsonb;
  v_guest_branch_id uuid;
BEGIN
  v_context := public.validate_guest_access_token(p_session_id, p_access_token);
  v_guest_branch_id := (v_context->>'branch_id')::uuid;
  RETURN public.set_colored_print_configuration_engine(
    p_submission_id, v_guest_branch_id, p_session_id, p_paper_size, p_paper_stock,
    p_quantity, p_finishing_code, p_folder_quantity, p_lamination_targets
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_guest_colored_print_configuration(uuid, text, uuid),
  public.set_guest_colored_print_configuration(uuid, text, uuid, public.paper_size, public.colored_paper_stock, integer, text, integer, jsonb)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.get_guest_colored_print_configuration(uuid, text, uuid),
  public.set_guest_colored_print_configuration(uuid, text, uuid, public.paper_size, public.colored_paper_stock, integer, text, integer, jsonb)
TO service_role;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner, swiftpress_function_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906205000_create_actor_neutral_colored_cost_and_proceed.sql

CREATE POLICY order_submissions_colored_cost_engine_all ON public.order_submissions FOR ALL TO swiftpress_registered_order_owner USING(service_code='colored_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending')) WITH CHECK(service_code='colored_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending'));
CREATE POLICY order_files_colored_cost_engine_select ON public.order_files FOR SELECT TO swiftpress_registered_order_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_analyses_colored_cost_engine_select ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner USING(service_code='colored_print' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=file_analyses.file_id AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_page_analyses_colored_cost_engine_select ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id WHERE a.id=file_page_analyses.file_analysis_id AND a.service_code='colored_print' AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_finishing_items_colored_cost_engine_select ON public.submission_finishing_items FOR SELECT TO swiftpress_registered_order_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_cost_items_colored_cost_engine_all ON public.submission_cost_items FOR ALL TO swiftpress_registered_order_owner USING(service_code='colored_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending'))) WITH CHECK(service_code='colored_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='colored_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending')));
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_function_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.get_colored_print_cost_preview_engine(
  p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'service', pg_catalog.jsonb_build_object(
      'code', service_record.code,
      'display_name', service_record.display_name
    ),
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'paper_stock_display_name', submission_record.calculation_snapshot->>'paper_stock_display_name',
    'quantity', submission_record.quantity,
    'total_pages', submission_record.total_pages,
    'printable_pages', (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer,
    'blank_pages', (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration,
    'calculation_snapshot', submission_record.calculation_snapshot,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'mime_type', file_record.mime_type,
          'page_count', file_record.page_count,
          'has_preview', file_record.preview_object_path IS NOT NULL
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
      )
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', cost_record.id,
          'item_type', cost_record.item_type,
          'description', cost_record.description,
          'quantity', cost_record.quantity,
          'unit_amount', cost_record.unit_amount,
          'line_amount', cost_record.line_amount,
          'is_provisional_snapshot', cost_record.is_provisional_snapshot,
          'metadata', cost_record.metadata
        ) ORDER BY cost_record.id
      )
      FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'finishing_amount', submission_record.finishing_amount,
    'total_amount', submission_record.total_amount
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.customer_id IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.total_pages IS NOT NULL
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot) = 'object'
    AND submission_record.calculation_snapshot->>'version' = '5'
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
    AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
    AND submission_record.calculation_snapshot->>'branch_id' = submission_record.branch_id::text
    AND submission_record.calculation_snapshot->>'paper_size' = submission_record.paper_size::text
    AND submission_record.calculation_snapshot->>'paper_stock'
      IS NOT DISTINCT FROM submission_record.colored_paper_stock::text
    AND submission_record.calculation_snapshot->>'copies' = submission_record.quantity::text
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'source_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'printable_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'blank_pages_skipped_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'monochrome_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'actual_color_pages_per_copy') = 'number'
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer
    AND submission_record.total_pages
      = (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;
CREATE FUNCTION public.calculate_colored_print_cost_engine(
  p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_base_tier text;
  v_visual_tier text;
  v_tier_label text;
  v_file_count integer;
  v_active_file_count integer;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_page_total numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files jsonb;
  v_page_work jsonb;
  v_pages jsonb;
  v_finishing jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_stock_name text;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.paper_size IS NULL
     OR v_submission.quantity <= 0
     OR (
       v_submission.colored_paper_stock IS NULL
       AND v_submission.paper_size NOT IN ('short', 'a4', 'long')
     )
     OR (
       v_submission.colored_paper_stock IS NOT NULL
       AND v_submission.paper_size NOT IN ('a4', 'a5')
     ) THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  v_stock_name := CASE v_submission.colored_paper_stock
    WHEN 'c2s_glossy_120' THEN 'C2S Glossy — 120 gsm'
    WHEN 'c2s_glossy_150' THEN 'C2S Glossy — 150 gsm'
    WHEN 'c2s_matte_150' THEN 'C2S Matte — 150 gsm'
    ELSE 'Standard Bond'
  END;

  SELECT
    counts.source_pages,
    counts.printable_pages,
    counts.blank_pages,
    counts.monochrome_pages,
    counts.actual_color_pages
  INTO v_source, v_printable, v_blank, v_mono, v_color
  FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;

  IF v_source IS NULL OR v_printable IS NULL OR v_printable = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'canonical_sha256_hex', file_record.canonical_sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )
  INTO v_file_count, v_active_file_count, v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_file_count <> v_active_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    COALESCE(
      pg_catalog.bool_or(
        page_record.analysis_payload->>'algorithm_version'
          IS DISTINCT FROM 'colored-printable-color-v5'
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
          page_record.analysis_payload->>'page_classification'
          WHEN 'BLANK' THEN 'blank'
          WHEN 'MONOCHROME' THEN 'bw'
          ELSE 'colored'
        END
        OR page_record.coverage_tier_id IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(
          page_record.analysis_payload->'commercial_coverage_pct'
        ) IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(
            page_record.analysis_payload->'colored_pricing_coverage_pct'
          ) IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR (
          page_record.analysis_payload->>'color_detection_state' = 'UNCERTAIN'
          AND page_record.analysis_payload->>'page_classification' <> 'ACTUAL_COLOR'
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'BLANK'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'true'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only'
              IS DISTINCT FROM 'false'
          )
        )
      ),
      false
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'page_number', page_record.page_number,
        'analysis_payload', page_record.analysis_payload,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence
      ) ORDER BY file_record.file_sequence, page_record.page_number
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number,
        'tier_code', page_record.tier_code_snapshot,
        'tier_name', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'colored_coverage_pct', page_record.colored_coverage_pct,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_invalid_evidence, v_page_work, v_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'colored_print'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      page_number integer,
      analysis_payload jsonb,
      colored_pricing_coverage_pct numeric,
      original_file_name text,
      file_sequence integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'page_classification' = 'BLANK' THEN
      v_base_tier := 'colored_blank';
      v_tier_label := 'Blank';
    ELSIF v_page.analysis_payload->>'page_classification' = 'MONOCHROME' THEN
      v_base_tier := CASE
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 25
          THEN 'bw_minimum'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 50
          THEN 'bw_quarter'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 75
          THEN 'bw_half'
        ELSE 'bw_whole'
      END;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND tier_record.tier_code = v_base_tier
        AND rate_record.is_active
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable'
          USING ERRCODE = '55000';
      END IF;

      IF v_page.analysis_payload->>'visual_only' <> 'true' THEN
        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - Monochrome — B&W Pricing',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'base',
            'classification', 'MONOCHROME',
            'pricing_family', 'bw',
            'bw_tier_code', v_base_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'visual_content_state' = 'DETECTED' THEN
        v_visual_tier := CASE
          WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50
            THEN 'bw_visual_high'
          ELSE 'bw_visual_low'
        END;

        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = v_visual_tier
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W visual surcharge',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'visual_content',
            'classification', 'MONOCHROME',
            'bw_tier_code', v_visual_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'logo_state' = 'DETECTED' THEN
        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = 'bw_logo'
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W logo',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'logo',
            'classification', 'MONOCHROME'
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      CONTINUE;
    ELSE
      v_base_tier := CASE
        WHEN v_page.colored_pricing_coverage_pct <= 17.29 THEN 'colored_minimum'
        WHEN v_page.colored_pricing_coverage_pct <= 26.73 THEN 'colored_quarter'
        WHEN v_page.colored_pricing_coverage_pct <= 40.97 THEN 'colored_medium'
        ELSE 'colored_whole'
      END;
      v_tier_label := CASE v_base_tier
        WHEN 'colored_minimum' THEN 'Minimum Color'
        WHEN 'colored_quarter' THEN 'Quarter Color'
        WHEN 'colored_medium' THEN 'Medium Color'
        ELSE 'Whole Color'
      END;
    END IF;

    SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
    INTO v_rate
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE rate_record.service_code = 'colored_print'
      AND rate_record.paper_size=v_submission.paper_size
      AND tier_record.tier_code = v_base_tier
      AND rate_record.is_active
      AND tier_record.is_active;

    IF NOT FOUND OR (v_base_tier = 'colored_blank' AND v_rate.amount<>0) THEN
      RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable'
        USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'colored_print', v_page.id,
      v_rate.id,
      pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,
        v_page.page_number,
        v_tier_label
      ),
      v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.analysis_payload->>'page_classification',
        'pricing_family', CASE
          WHEN v_base_tier = 'colored_blank' THEN 'blank'
          ELSE 'colored'
        END,
        'colored_tier_code', v_base_tier,
        'colored_pricing_coverage_pct', v_page.colored_pricing_coverage_pct,
        'bw_surcharges_applied', false,
        'production_skipped', v_base_tier = 'colored_blank'
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  FOR v_rate IN
    SELECT
      finishing_item.*,
      rate_record.id AS rate_id,
      rate_record.amount,
      rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_item
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_item.finishing_code
     AND rate_record.is_active
    WHERE finishing_item.submission_id = p_submission_id
    ORDER BY finishing_item.id
  LOOP
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'colored_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'),
      0
    ),
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (
        WHERE item_type IN ('staple', 'folder', 'lamination')
      ),
      0
    )
  INTO v_page_total, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_item) ORDER BY finishing_item.id),
    '[]'::jsonb
  )
  INTO v_finishing
  FROM public.submission_finishing_items AS finishing_item
  WHERE finishing_item.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_source,
      subtotal_amount = v_page_total,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_total + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version', 5,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', 'colored-printable-color-v5',
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'paper_stock', v_submission.colored_paper_stock,
        'paper_stock_display_name', v_stock_name,
        'copies', v_submission.quantity,
        'source_pages_per_copy', v_source,
        'printable_pages_per_copy', v_printable,
        'blank_pages_skipped_per_copy', v_blank,
        'monochrome_pages_per_copy', v_mono,
        'actual_color_pages_per_copy', v_color,
        'files', v_files,
        'page_analyses', v_pages,
        'finishing_items', v_finishing,
        'subtotal_amount', v_page_total,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_total + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_colored_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;
$function$;
CREATE FUNCTION public.proceed_colored_print_submission_engine(
  p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_printable integer;
  v_locked_at timestamptz;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_colored_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_cost_preview :=
    public.calculate_colored_print_cost_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);

  v_printable := (v_cost_preview->>'printable_pages')::integer;
  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'colored_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_printable IS NULL
     OR v_printable <= 0
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid) TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_guest_colored_print_cost_preview(p_session_id uuid,p_access_token text,p_submission_id uuid)RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $b$DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_colored_print_cost_preview_engine(p_submission_id,NULL,p_session_id,b);END$b$;
CREATE FUNCTION public.calculate_guest_colored_print_cost(p_session_id uuid,p_access_token text,p_submission_id uuid)RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $b$DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.calculate_colored_print_cost_engine(p_submission_id,NULL,p_session_id,b);END$b$;
CREATE FUNCTION public.proceed_guest_colored_print_submission(p_session_id uuid,p_access_token text,p_submission_id uuid)RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $b$DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.proceed_colored_print_submission_engine(p_submission_id,NULL,p_session_id,b);END$b$;
REVOKE ALL ON FUNCTION public.get_guest_colored_print_cost_preview(uuid,text,uuid),public.calculate_guest_colored_print_cost(uuid,text,uuid),public.proceed_guest_colored_print_submission(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_colored_print_cost_preview(uuid,text,uuid),public.calculate_guest_colored_print_cost(uuid,text,uuid),public.proceed_guest_colored_print_submission(uuid,text,uuid) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906206000_create_actor_neutral_photo_configuration_cost_and_proceed.sql

GRANT SELECT (id,branch_id,customer_id,guest_session_id,service_code,order_type,status,branch_locked_at,configuration_locked_at,expires_at,photo_option_id,photo_material,quantity,calculation_snapshot,subtotal_amount,finishing_amount,addon_amount,total_amount)
ON public.order_submissions TO swiftpress_customer_configuration_owner;
GRANT UPDATE (quantity,photo_option_id,photo_material,calculation_snapshot,subtotal_amount,finishing_amount,addon_amount,total_amount)
ON public.order_submissions TO swiftpress_customer_configuration_owner;

CREATE POLICY order_submissions_photo_actor_engine_all ON public.order_submissions
FOR ALL TO swiftpress_customer_configuration_owner
USING (service_code='photo_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp())
WITH CHECK (service_code='photo_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL AND expires_at>pg_catalog.clock_timestamp());
CREATE POLICY order_files_photo_actor_engine_select ON public.order_files
FOR SELECT TO swiftpress_customer_configuration_owner
USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='photo_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY order_submissions_photo_cost_engine_all ON public.order_submissions
FOR ALL TO swiftpress_registered_order_owner
USING (service_code='photo_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending'))
WITH CHECK (service_code='photo_print' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND branch_locked_at IS NOT NULL AND expires_at>pg_catalog.clock_timestamp() AND status IN('draft','payment_pending'));
CREATE POLICY order_files_photo_cost_engine_select ON public.order_files
FOR SELECT TO swiftpress_registered_order_owner
USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.service_code='photo_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY file_analyses_photo_cost_engine_select ON public.file_analyses
FOR SELECT TO swiftpress_registered_order_owner USING (service_code='photo_print' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=file_analyses.file_id AND s.service_code='photo_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY submission_cost_items_photo_cost_engine_all ON public.submission_cost_items
FOR ALL TO swiftpress_registered_order_owner
USING (service_code='photo_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='photo_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending')))
WITH CHECK (service_code='photo_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='photo_print' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.expires_at>pg_catalog.clock_timestamp() AND s.status IN('draft','payment_pending')));

GRANT swiftpress_customer_configuration_owner,swiftpress_registered_order_owner,swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner,swiftpress_registered_order_owner,swiftpress_function_owner;

SET ROLE swiftpress_customer_configuration_owner;

CREATE FUNCTION public.get_photo_print_configuration_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_result jsonb;
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
  RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023';
 END IF;
 SELECT pg_catalog.jsonb_build_object(
  'submission_id',s.id,'service_code',s.service_code,'selected_option_code',o.code,'selected_material',s.photo_material,'quantity',s.quantity,
  'selected_add_ons',COALESCE(s.calculation_snapshot->'draft_photo_configuration'->'selected_add_ons','[]'::jsonb),
  'name_to_display',s.calculation_snapshot->'draft_photo_configuration'->>'name_to_display',
  'options',(SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('code',x.code,'category',x.category,'display_name',x.display_name,'description',x.description,'included_quantity',x.included_quantity,'default_material',x.default_material,'configuration',x.configuration,'rates',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('material',r.material,'amount',r.amount) ORDER BY r.material NULLS FIRST) FROM public.photo_print_rates r WHERE r.photo_option_id=x.id AND r.is_active),'[]'::jsonb)) ORDER BY x.sort_order) FROM public.photo_print_options x WHERE x.is_active AND x.is_orderable AND x.category IN ('package','loose_print')),
  'file',(SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'validation_status',f.validation_status) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL ORDER BY f.file_sequence LIMIT 1)
 ) INTO v_result
 FROM public.order_submissions s LEFT JOIN public.photo_print_options o ON o.id=s.photo_option_id
 WHERE s.id=p_submission_id AND s.service_code='photo_print' AND s.status='draft' AND s.configuration_locked_at IS NULL
 AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id=p_guest_session_id
 AND s.branch_id=p_guest_branch_id AND s.expires_at>pg_catalog.clock_timestamp();
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE='P0002'; END IF;
 RETURN v_result;
END;$f$;

RESET ROLE;
SET ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.calculate_photo_print_cost_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE s public.order_submissions%ROWTYPE;o public.photo_print_options%ROWTYPE;r public.photo_print_rates%ROWTYPE;d jsonb;a text;a_amount numeric(12,2);addon numeric(12,2):=0;a_seconds integer:=0;pieces integer;etc integer;a_count integer;components jsonb;file_snapshot jsonb;inventory jsonb;rate_material public.photo_material;
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND x.status='draft' AND x.configuration_locked_at IS NULL
 AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002'; END IF;
 d:=s.calculation_snapshot->'draft_photo_configuration';IF pg_catalog.jsonb_typeof(d)<>'object' OR d->>'quantity' IS DISTINCT FROM s.quantity::text THEN RAISE EXCEPTION 'SwiftPress Photo configuration is incomplete' USING ERRCODE='55000';END IF;
 SELECT * INTO o FROM public.photo_print_options WHERE id=s.photo_option_id AND code=d->>'option_code' AND category::text=d->>'mode' AND is_active AND is_orderable;
 IF NOT FOUND OR o.category='studio_display_only' THEN RAISE EXCEPTION 'SwiftPress Photo option is unavailable' USING ERRCODE='55000';END IF;
 IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL AND validation_status='valid' AND mime_type IN('image/jpeg','image/png') AND extension IN('jpg','jpeg','png'))<>1 OR EXISTS(SELECT 1 FROM public.file_analyses fa JOIN public.order_files f ON f.id=fa.file_id WHERE f.submission_id=p_submission_id) THEN RAISE EXCEPTION 'Exactly one validated Photo image without AFA is required' USING ERRCODE='55000';END IF;
 rate_material:=CASE WHEN o.category='loose_print' THEN s.photo_material ELSE NULL END;
 IF (o.category='package' AND (s.photo_material IS NOT NULL OR o.default_material<>'matte')) OR (o.category='loose_print' AND s.photo_material IS NULL) THEN RAISE EXCEPTION 'SwiftPress Photo material selection is invalid' USING ERRCODE='55000';END IF;
 SELECT * INTO r FROM public.photo_print_rates WHERE photo_option_id=o.id AND material IS NOT DISTINCT FROM rate_material AND is_active;IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo rate is unavailable' USING ERRCODE='55000';END IF;
 IF pg_catalog.jsonb_typeof(d->'selected_add_ons')<>'array' THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_array_length(d->'selected_add_ons') INTO a_count;
 IF d->'selected_add_ons'?'formal_attire' AND d->'selected_add_ons'?'toga' THEN RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE='22023';END IF;
 IF o.category='loose_print' AND a_count<>0 THEN RAISE EXCEPTION 'Loose Photo Print cannot use Package add-ons' USING ERRCODE='55000';END IF;
 IF d->'selected_add_ons'?'with_name' AND (d->>'name_to_display' IS NULL OR pg_catalog.btrim(d->>'name_to_display')='') THEN RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE='22023';END IF;
 DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,(CASE WHEN o.category='package' THEN 'photo_package' ELSE 'photo_loose_print' END)::public.cost_item_type,'photo_print',r.id,CASE WHEN o.category='package' THEN o.display_name||' base' ELSE o.display_name||' - '||CASE s.photo_material WHEN 'glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END END,s.quantity,r.amount,r.is_provisional,pg_catalog.jsonb_build_object('charge_basis',CASE WHEN o.category='package' THEN 'complete_set' ELSE 'physical_piece' END));
 FOR a IN SELECT value FROM pg_catalog.jsonb_array_elements_text(d->'selected_add_ons') LOOP
  IF a NOT IN('with_name','formal_attire','toga') OR NOT(o.configuration->'add_ons'?a) THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
  a_amount:=(o.configuration->'add_ons'->a->>'amount')::numeric;addon:=addon+a_amount;a_seconds:=a_seconds+(o.configuration->'add_ons'->a->>'etc_seconds')::integer;
  INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'photo_package','photo_print',r.id,o.configuration->'add_ons'->a->>'display_name',1,a_amount,false,pg_catalog.jsonb_build_object('charge_basis','once_per_order','add_on_code',a));
 END LOOP;
 pieces:=CASE WHEN o.category='package' THEN o.included_quantity*s.quantity ELSE s.quantity END;
 components:=CASE WHEN o.category='package' THEN (SELECT pg_catalog.jsonb_agg(c.value||pg_catalog.jsonb_build_object('total_quantity',(c.value->>'quantity')::integer*s.quantity)) FROM pg_catalog.jsonb_array_elements(o.configuration->'components') c(value)) ELSE '[]'::jsonb END;
 IF (SELECT pg_catalog.count(*) FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active)<>1 THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_build_object('usage_rule_id',u.id,'inventory_item_id',i.id,'inventory_item_code',i.code,'consumption_basis',u.consumption_basis,'quantity_per_unit',u.quantity_per_unit,'is_provisional',u.is_provisional,'formula_parameters',u.formula_parameters) INTO inventory FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active;
 IF inventory IS NULL OR inventory->>'is_provisional' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 etc:=CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer+a_seconds+pieces*(o.configuration->>'per_piece_seconds')::integer ELSE pieces*(o.configuration->>'per_piece_seconds')::integer END;
 SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'extension',f.extension,'sha256_hex',f.sha256_hex) INTO file_snapshot FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
 UPDATE public.order_submissions SET subtotal_amount=r.amount*quantity,finishing_amount=0,addon_amount=addon,total_amount=r.amount*quantity+addon,total_pages=NULL,uses_provisional_configuration=true,calculation_snapshot=pg_catalog.jsonb_build_object('version',1,'service_code','photo_print','branch_id',branch_id,'draft_photo_configuration',d,'photo_configuration',pg_catalog.jsonb_build_object('mode',o.category,'option_id',o.id,'option_code',o.code,'option_name',o.display_name,'dimensions',o.configuration->>'dimensions','sets_or_pieces',quantity,'quantity_label',CASE WHEN o.category='package' THEN 'Sets' ELSE 'Pieces' END,'included_quantity_per_set',o.included_quantity,'components',components,'total_physical_pieces',pieces,'material',CASE WHEN o.category='package' THEN 'matte' ELSE photo_material::text END,'material_display_name',CASE WHEN o.category='package' THEN 'Matte Photo Paper' WHEN photo_material='glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END,'white_background_required',o.category='package','selected_add_ons',d->'selected_add_ons','name_to_display',d->>'name_to_display','base_rate_id',r.id,'base_unit_amount',r.amount,'preparation_seconds',CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer ELSE 0 END,'add_on_seconds',a_seconds,'per_piece_seconds',(o.configuration->>'per_piece_seconds')::integer,'etc_seconds',etc),'file',file_snapshot,'inventory_usage',inventory,'subtotal_amount',r.amount*quantity,'addon_amount',addon,'total_amount',r.amount*quantity+addon) WHERE id=p_submission_id;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

CREATE FUNCTION public.proceed_photo_print_submission_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE s public.order_submissions%ROWTYPE;items numeric(12,2);
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT * INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002';END IF;
 IF s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL THEN RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);END IF;
 PERFORM public.calculate_photo_print_cost_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;SELECT pg_catalog.sum(line_amount) INTO items FROM public.submission_cost_items WHERE submission_id=p_submission_id AND service_code='photo_print';
 IF s.status<>'draft' OR s.configuration_locked_at IS NOT NULL OR s.total_amount<=0 OR items IS DISTINCT FROM s.total_amount OR pg_catalog.jsonb_typeof(s.calculation_snapshot->'photo_configuration')<>'object' THEN RAISE EXCEPTION 'SwiftPress Photo submission is not eligible to Proceed' USING ERRCODE='55000';END IF;
 UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=pg_catalog.clock_timestamp(),calculation_snapshot=calculation_snapshot||pg_catalog.jsonb_build_object('locked_at',pg_catalog.clock_timestamp(),'locked_total_amount',total_amount) WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission changed concurrently' USING ERRCODE='40001';END IF;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

RESET ROLE;
SET ROLE swiftpress_customer_configuration_owner;
CREATE FUNCTION public.set_photo_print_configuration_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid,p_mode text,p_option_code text,p_material public.photo_material,p_quantity integer,p_add_ons jsonb,p_name_to_display text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE v_option public.photo_print_options%ROWTYPE;v_add_on text;v_count integer;v_distinct integer;
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 IF p_mode NOT IN('package','loose_print') OR p_quantity IS NULL OR p_quantity<1 OR p_add_ons IS NULL OR pg_catalog.jsonb_typeof(p_add_ons)<>'array' THEN RAISE EXCEPTION 'SwiftPress Photo configuration is invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_option FROM public.photo_print_options WHERE code=p_option_code AND category::text=p_mode AND is_active AND is_orderable;
 IF NOT FOUND THEN RAISE EXCEPTION 'The selected Photo Print option is unavailable' USING ERRCODE='22023'; END IF;
 SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT value) INTO v_count,v_distinct FROM pg_catalog.jsonb_array_elements_text(p_add_ons);
 IF v_count<>v_distinct OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements_text(p_add_ons) a(value) WHERE a.value NOT IN('with_name','formal_attire','toga')) THEN RAISE EXCEPTION 'Photo Package add-on selection is invalid' USING ERRCODE='22023'; END IF;
 IF p_add_ons?'formal_attire' AND p_add_ons?'toga' THEN RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE='22023'; END IF;
 IF p_mode='package' THEN
  IF p_material IS NOT NULL OR v_option.default_material<>'matte' THEN RAISE EXCEPTION 'Photo Packages use Matte Photo Paper' USING ERRCODE='22023'; END IF;
  FOR v_add_on IN SELECT value FROM pg_catalog.jsonb_array_elements_text(p_add_ons) LOOP IF NOT(v_option.configuration->'add_ons'?v_add_on) THEN RAISE EXCEPTION 'Photo Package add-on is unavailable' USING ERRCODE='22023'; END IF; END LOOP;
  IF p_add_ons?'with_name' AND (p_name_to_display IS NULL OR pg_catalog.btrim(p_name_to_display)='') THEN RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE='22023'; END IF;
  IF NOT(p_add_ons?'with_name') AND p_name_to_display IS NOT NULL THEN RAISE EXCEPTION 'Name to Display requires the With Name add-on' USING ERRCODE='22023'; END IF;
 ELSE
  IF p_material IS NULL OR v_count<>0 OR p_name_to_display IS NOT NULL THEN RAISE EXCEPTION 'Loose Photo Print requires one material and no Package add-ons' USING ERRCODE='22023'; END IF;
 END IF;
 IF p_name_to_display IS NOT NULL AND pg_catalog.length(p_name_to_display)>120 THEN RAISE EXCEPTION 'Name to Display is too long' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='photo_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id=p_guest_session_id AND s.branch_id=p_guest_branch_id AND s.expires_at>pg_catalog.clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE='P0002'; END IF;
 IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL AND validation_status='valid' AND mime_type IN('image/jpeg','image/png') AND extension IN('jpg','jpeg','png'))<>1 THEN RAISE EXCEPTION 'One valid customer photo is required' USING ERRCODE='55000'; END IF;
 UPDATE public.order_submissions SET photo_option_id=v_option.id,photo_material=CASE WHEN p_mode='loose_print' THEN p_material ELSE NULL END,quantity=p_quantity,paper_size=NULL,book_title_line_count=0,book_name_count=0,subtotal_amount=0,finishing_amount=0,addon_amount=0,total_amount=0,calculation_snapshot=pg_catalog.jsonb_build_object('draft_photo_configuration',pg_catalog.jsonb_build_object('mode',p_mode,'option_code',p_option_code,'material',CASE WHEN p_mode='loose_print' THEN p_material::text ELSE 'matte' END,'quantity',p_quantity,'selected_add_ons',p_add_ons,'name_to_display',p_name_to_display)) WHERE id=p_submission_id;
 RETURN public.get_photo_print_configuration_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

RESET ROLE;
SET ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.get_photo_print_cost_preview_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_result jsonb;
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'status',s.status,'is_locked',s.configuration_locked_at IS NOT NULL,'branch',pg_catalog.jsonb_build_object('id',b.id,'name',b.name,'address',b.address),'service',pg_catalog.jsonb_build_object('code',v.code,'display_name',v.display_name),'photo_configuration',s.calculation_snapshot->'photo_configuration','files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'mime_type',f.mime_type) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb),'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',i.id,'item_type',i.item_type,'description',i.description,'quantity',i.quantity,'unit_amount',i.unit_amount,'line_amount',i.line_amount,'metadata',i.metadata) ORDER BY i.id) FROM public.submission_cost_items i WHERE i.submission_id=s.id),'[]'::jsonb),'subtotal_amount',s.subtotal_amount,'addon_amount',s.addon_amount,'total_amount',s.total_amount,'uses_provisional_configuration',s.uses_provisional_configuration) INTO v_result FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id JOIN public.services v ON v.code=s.service_code WHERE s.id=p_submission_id AND s.service_code='photo_print' AND s.status IN('draft','payment_pending') AND s.total_amount>0 AND pg_catalog.jsonb_typeof(s.calculation_snapshot->'photo_configuration')='object' AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id=p_guest_session_id AND s.branch_id=p_guest_branch_id AND s.expires_at>pg_catalog.clock_timestamp();
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo preview is unavailable' USING ERRCODE='P0002'; END IF;RETURN v_result;
END;$f$;

RESET ROLE;
ALTER FUNCTION public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid) OWNER TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
REVOKE ALL ON FUNCTION public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid),public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text),public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid),public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text) TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid),public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid),public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid) TO swiftpress_function_owner;

RESET ROLE;
SET ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_guest_photo_print_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_photo_print_configuration_engine(p_submission_id,NULL,p_session_id,b);END;$f$;
CREATE FUNCTION public.set_guest_photo_print_configuration(p_session_id uuid,p_access_token text,p_submission_id uuid,p_mode text,p_option_code text,p_material public.photo_material,p_quantity integer,p_add_ons jsonb,p_name_to_display text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.set_photo_print_configuration_engine(p_submission_id,NULL,p_session_id,b,p_mode,p_option_code,p_material,p_quantity,p_add_ons,p_name_to_display);END;$f$;
CREATE FUNCTION public.get_guest_photo_print_cost_preview(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.get_photo_print_cost_preview_engine(p_submission_id,NULL,p_session_id,b);END;$f$;
CREATE FUNCTION public.calculate_guest_photo_print_cost(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.calculate_photo_print_cost_engine(p_submission_id,NULL,p_session_id,b);END;$f$;
CREATE FUNCTION public.proceed_guest_photo_print_submission(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$ DECLARE z jsonb;b uuid;BEGIN z:=public.validate_guest_access_token(p_session_id,p_access_token);b:=(z->>'branch_id')::uuid;RETURN public.proceed_photo_print_submission_engine(p_submission_id,NULL,p_session_id,b);END;$f$;
REVOKE ALL ON FUNCTION public.get_guest_photo_print_configuration(uuid,text,uuid),public.set_guest_photo_print_configuration(uuid,text,uuid,text,text,public.photo_material,integer,jsonb,text),public.get_guest_photo_print_cost_preview(uuid,text,uuid),public.calculate_guest_photo_print_cost(uuid,text,uuid),public.proceed_guest_photo_print_submission(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_photo_print_configuration(uuid,text,uuid),public.set_guest_photo_print_configuration(uuid,text,uuid,text,text,public.photo_material,integer,jsonb,text),public.get_guest_photo_print_cost_preview(uuid,text,uuid),public.calculate_guest_photo_print_cost(uuid,text,uuid),public.proceed_guest_photo_print_submission(uuid,text,uuid) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner,swiftpress_registered_order_owner,swiftpress_function_owner;
REVOKE swiftpress_customer_configuration_owner,swiftpress_registered_order_owner,swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260915020000_create_guest_analysis_completion_boundary.sql

-- Guest completion has the established trusted result contract, not Registered eligibility.
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.complete_guest_file_analysis(
  p_analysis_id uuid,
  p_total_pages integer,
  p_summary jsonb,
  p_page_results jsonb
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path=pg_catalog
AS $function$
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_inserted_page_count bigint;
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
    AND file_record.storage_scope='walk_in_temporary'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status='valid'::public.file_validation_status
    AND file_record.page_count>0
    AND submission_record.order_type='walk_in'::public.order_type
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.status='draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp();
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
      IF p_summary->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5' THEN RAISE EXCEPTION 'SwiftPress Colored completion requires the current v5 analyzer contract' USING ERRCODE='22023'; END IF;
      IF EXISTS(
        SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(
          coverage_tier_id uuid,colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb
        )
        WHERE parsed_result.coverage_tier_id IS NULL
          OR parsed_result.colored_coverage_pct IS NULL OR parsed_result.colored_coverage_pct NOT BETWEEN 0 AND 100
          OR parsed_result.colored_pricing_coverage_pct IS NULL OR parsed_result.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
          OR pg_catalog.jsonb_typeof(parsed_result.analysis_payload) IS DISTINCT FROM 'object'
          OR parsed_result.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
          OR parsed_result.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR')
          OR parsed_result.analysis_payload->>'pricing_override' IS NOT NULL
          OR parsed_result.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE parsed_result.analysis_payload->>'page_classification' WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_coverage_pct END
          OR CASE WHEN pg_catalog.jsonb_typeof(parsed_result.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (parsed_result.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM parsed_result.colored_pricing_coverage_pct END
      ) THEN RAISE EXCEPTION 'SwiftPress Colored completion requires valid v5 standard pricing evidence' USING ERRCODE='22023'; END IF;
    END IF;

    SELECT pg_catalog.count(*) INTO v_valid_tier_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(coverage_tier_id uuid)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true;
    IF v_valid_tier_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress every page result requires an active coverage tier for the analysis service' USING ERRCODE='22023'; END IF;

    INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
    SELECT p_analysis_id,parsed_result.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,COALESCE(parsed_result.has_graphic,false),parsed_result.black_coverage_pct,parsed_result.colored_coverage_pct,parsed_result.colored_pricing_coverage_pct,COALESCE(parsed_result.analysis_payload,'{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results) AS parsed_result(page_number integer,coverage_tier_id uuid,has_graphic boolean,black_coverage_pct numeric(5,2),colored_coverage_pct numeric(5,2),colored_pricing_coverage_pct numeric(5,2),analysis_payload jsonb)
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=parsed_result.coverage_tier_id AND tier_record.service_code=v_service_code AND tier_record.is_active=true
    ORDER BY parsed_result.page_number;
    GET DIAGNOSTICS v_inserted_page_count=ROW_COUNT;
    IF v_inserted_page_count<>p_total_pages THEN RAISE EXCEPTION 'SwiftPress active coverage-tier configuration changed during page-result persistence' USING ERRCODE='55000'; END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record SET status='completed'::public.analysis_status,total_pages=p_total_pages,summary=p_summary,error_code=NULL,error_message=NULL,completed_at=pg_catalog.now() WHERE analysis_record.id=p_analysis_id AND analysis_record.status='processing'::public.analysis_status;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress file analysis state changed concurrently' USING ERRCODE='55000'; END IF;
  RETURN p_analysis_id;
END;
$function$;

CREATE FUNCTION public.complete_guest_file_analysis_attempt(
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
  PERFORM 1 FROM public.file_analyses AS analysis_record
  WHERE analysis_record.id=p_analysis_id
    AND analysis_record.status='processing'::public.analysis_status
    AND analysis_record.worker_id=pg_catalog.btrim(p_worker_id)
    AND analysis_record.lease_expires_at>pg_catalog.clock_timestamp()
  FOR UPDATE OF analysis_record;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress analysis attempt is no longer owned by this worker'
      USING ERRCODE='P0002';
  END IF;

  -- Match the durable boundary's lock ordering: analysis, then submission.
  PERFORM 1 FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id
  WHERE analysis_record.id=p_analysis_id
    AND file_record.order_id IS NULL
    AND submission_record.status='draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE OF submission_record;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canceled or locked analysis cannot be completed'
      USING ERRCODE='P0002';
  END IF;
  RETURN public.complete_guest_file_analysis(p_analysis_id,p_total_pages,p_summary,p_page_results);
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb),
  public.complete_guest_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.complete_guest_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)
TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres;

-- Guest-specific durable release boundary. The established Registered release
-- function remains unchanged.
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.release_guest_file_analysis_attempt(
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
    AND analysis_record.service_code IN ('bw_print','colored_print','book_binding')
    AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
    AND file_record.order_id IS NULL
    AND submission_record.order_type = 'walk_in'::public.order_type
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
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
        completed_at = pg_catalog.clock_timestamp(),
        worker_id = NULL,
        lease_expires_at = NULL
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
      worker_id = NULL,
      lease_expires_at = NULL,
      attempt_count = GREATEST(attempt_count - 1, 0)
  WHERE id = p_analysis_id;
  RETURN pg_catalog.jsonb_build_object('released', true, 'canceled_submission_id', NULL);
END;
$function$;

REVOKE ALL ON FUNCTION public.release_guest_file_analysis_attempt(uuid,text)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.release_guest_file_analysis_attempt(uuid,text)
TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres;

-- Final contract source reconciled from 20260916000000_align_guest_analysis_engine_algorithm_identity.sql

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

-- get_guest_bw_print_analysis_results final definition was consolidated at its first dependency-safe position.

-- get_guest_colored_print_analysis_results final definition was consolidated at its first dependency-safe position.

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

REVOKE ALL ON FUNCTION
  public.get_guest_bw_print_analysis_results(uuid,text,uuid),
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_guest_bw_print_analysis_results(uuid,text,uuid),
  public.get_guest_colored_print_analysis_results(uuid,text,uuid)
TO service_role;

-- Final contract source reconciled from 20260916010000_align_colored_configuration_engine_algorithm_identity.sql

GRANT SELECT (summary)
ON public.file_analyses
TO swiftpress_customer_configuration_owner;

GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;

SET ROLE swiftpress_customer_configuration_owner;

-- get_colored_print_configuration_engine final definition was consolidated at its first dependency-safe position.

-- set_colored_print_configuration_engine final definition was consolidated at its first dependency-safe position.

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE ALL PRIVILEGES ON TABLE public.file_analyses,public.file_page_analyses FROM service_role;
REVOKE ALL PRIVILEGES ON TABLE public.file_analyses,public.file_page_analyses FROM PUBLIC,anon,authenticated;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_file_analysis_owner,swiftpress_customer_configuration_owner,swiftpress_registered_order_owner;
REVOKE swiftpress_function_owner,swiftpress_file_analysis_owner,swiftpress_customer_configuration_owner,swiftpress_registered_order_owner FROM postgres;
NOTIFY pgrst,'reload schema';
COMMIT;
