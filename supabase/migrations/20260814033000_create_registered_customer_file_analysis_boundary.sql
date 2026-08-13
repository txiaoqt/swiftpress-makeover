BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Trusted Registered-Customer Automated File Analysis boundary.
--
-- service_role may invoke four protected lifecycle RPCs but is
-- not granted direct access to AFA application tables. AFA is
-- restricted to validated Registered-Customer files for B&W
-- Print, Colored Print, and Book Binding. Pricing is outside
-- this boundary.
-- ============================================================

-- ------------------------------------------------------------
-- DEDICATED FILE-ANALYSIS OWNER
-- ------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_analysis_owner'
  ) THEN
    EXECUTE
      'CREATE ROLE swiftpress_file_analysis_owner '
      'NOSUPERUSER NOCREATEDB NOCREATEROLE '
      'NOINHERIT NOLOGIN NOREPLICATION NOBYPASSRLS';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_analysis_owner'
      AND (
        rolcanlogin
        OR rolinherit
        OR rolsuper
        OR rolcreatedb
        OR rolcreaterole
        OR rolreplication
        OR rolbypassrls
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_file_analysis_owner exists with unsafe role attributes';
  END IF;
END;
$$;

COMMENT ON ROLE swiftpress_file_analysis_owner IS
  'Dedicated non-login owner for trusted SwiftPress Registered-Customer Automated File Analysis RPCs.';

-- ------------------------------------------------------------
-- LEAST-PRIVILEGE TABLE DEPENDENCIES
-- ------------------------------------------------------------

GRANT SELECT (
  id,
  submission_id,
  order_id,
  storage_scope,
  mime_type,
  extension,
  original_bucket,
  original_object_path,
  preview_bucket,
  preview_object_path,
  page_count,
  validation_status,
  deleted_at
)
ON TABLE public.order_files
TO swiftpress_file_analysis_owner;

GRANT SELECT (
  id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  status,
  branch_locked_at,
  configuration_locked_at
)
ON TABLE public.order_submissions
TO swiftpress_file_analysis_owner;

GRANT SELECT (
  code,
  requires_afa
)
ON TABLE public.services
TO swiftpress_file_analysis_owner;

GRANT SELECT (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct,
  sort_order,
  is_active
)
ON TABLE public.coverage_tiers
TO swiftpress_file_analysis_owner;

GRANT SELECT (
  id,
  file_id,
  service_code,
  status,
  engine_version,
  total_pages,
  summary,
  error_code,
  error_message,
  started_at,
  completed_at
)
ON TABLE public.file_analyses
TO swiftpress_file_analysis_owner;

GRANT INSERT (
  id,
  file_id,
  service_code,
  status
)
ON TABLE public.file_analyses
TO swiftpress_file_analysis_owner;

GRANT UPDATE (
  status,
  engine_version,
  total_pages,
  summary,
  error_code,
  error_message,
  started_at,
  completed_at
)
ON TABLE public.file_analyses
TO swiftpress_file_analysis_owner;

GRANT SELECT (
  id,
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  has_graphic,
  black_coverage_pct,
  colored_coverage_pct,
  analysis_payload
)
ON TABLE public.file_page_analyses
TO swiftpress_file_analysis_owner;

GRANT INSERT (
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  has_graphic,
  black_coverage_pct,
  colored_coverage_pct,
  analysis_payload
)
ON TABLE public.file_page_analyses
TO swiftpress_file_analysis_owner;

GRANT USAGE
ON SEQUENCE public.file_page_analyses_id_seq
TO swiftpress_file_analysis_owner;

-- ------------------------------------------------------------
-- RLS AND DEDICATED-OWNER POLICIES
-- ------------------------------------------------------------

ALTER TABLE public.file_analyses
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.file_page_analyses
  ENABLE ROW LEVEL SECURITY;

CREATE POLICY order_submissions_file_analysis_owner_select
ON public.order_submissions
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
);

CREATE POLICY order_files_file_analysis_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  storage_scope = 'registered'::public.storage_scope
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type =
        'registered'::public.order_type
      AND submission_record.customer_id IS NOT NULL
      AND submission_record.guest_session_id IS NULL
  )
);

CREATE POLICY file_analyses_file_analysis_owner_select
ON public.file_analyses
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  service_code IN (
    'bw_print',
    'colored_print',
    'book_binding'
  )
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope =
        'registered'::public.storage_scope
  )
);

CREATE POLICY file_analyses_file_analysis_owner_insert
ON public.file_analyses
FOR INSERT
TO swiftpress_file_analysis_owner
WITH CHECK (
  service_code IN (
    'bw_print',
    'colored_print',
    'book_binding'
  )
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    JOIN public.services AS service_record
      ON service_record.code = submission_record.service_code
    WHERE file_record.id = file_analyses.file_id
      AND file_record.deleted_at IS NULL
      AND file_record.storage_scope =
        'registered'::public.storage_scope
      AND file_record.order_id IS NULL
      AND file_record.validation_status =
        'valid'::public.file_validation_status
      AND file_record.page_count > 0
      AND submission_record.order_type =
        'registered'::public.order_type
      AND submission_record.customer_id IS NOT NULL
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status =
        'draft'::public.submission_status
      AND submission_record.branch_locked_at IS NOT NULL
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.service_code = file_analyses.service_code
      AND service_record.requires_afa = true
  )
);

CREATE POLICY file_analyses_file_analysis_owner_update
ON public.file_analyses
FOR UPDATE
TO swiftpress_file_analysis_owner
USING (
  service_code IN (
    'bw_print',
    'colored_print',
    'book_binding'
  )
)
WITH CHECK (
  service_code IN (
    'bw_print',
    'colored_print',
    'book_binding'
  )
);

CREATE POLICY file_page_analyses_file_analysis_owner_select
ON public.file_page_analyses
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    WHERE analysis_record.id =
      file_page_analyses.file_analysis_id
      AND analysis_record.service_code IN (
        'bw_print',
        'colored_print'
      )
  )
);

CREATE POLICY file_page_analyses_file_analysis_owner_insert
ON public.file_page_analyses
FOR INSERT
TO swiftpress_file_analysis_owner
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    WHERE analysis_record.id =
      file_page_analyses.file_analysis_id
      AND analysis_record.service_code IN (
        'bw_print',
        'colored_print'
      )
      AND analysis_record.status =
        'processing'::public.analysis_status
  )
);

-- ------------------------------------------------------------
-- QUEUE ELIGIBLE REGISTERED-CUSTOMER FILE
-- ------------------------------------------------------------

CREATE FUNCTION public.queue_registered_customer_file_analysis(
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
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status =
      'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND service_record.requires_afa = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer file is not eligible for Automated File Analysis'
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

COMMENT ON FUNCTION
  public.queue_registered_customer_file_analysis(uuid) IS
  'Idempotently queues one eligible validated pre-order Registered-Customer file for AFA without resetting existing work.';

-- ------------------------------------------------------------
-- CLAIM QUEUED ANALYSIS
-- ------------------------------------------------------------

CREATE FUNCTION public.claim_registered_customer_file_analysis(
  p_analysis_id uuid,
  p_engine_version text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_status public.analysis_status;
  v_service_code text;
  v_existing_engine_version text;
  v_engine_version text;
  v_context jsonb;
BEGIN
  IF p_analysis_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress analysis identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  v_engine_version := pg_catalog.btrim(p_engine_version);

  IF p_engine_version IS NULL
     OR v_engine_version = ''
     OR pg_catalog.length(v_engine_version) > 255
     OR v_engine_version ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION
      'SwiftPress analysis engine version must be safe and nonblank'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:file-analysis:analysis:' || p_analysis_id::text,
      0
    )
  );

  SELECT
    analysis_record.status,
    analysis_record.service_code,
    analysis_record.engine_version
  INTO
    v_status,
    v_service_code,
    v_existing_engine_version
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
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status =
      'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress file analysis is not eligible to be claimed'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_service_code IN ('bw_print', 'colored_print')
     AND NOT EXISTS (
       SELECT 1
       FROM public.coverage_tiers AS tier_record
       WHERE tier_record.service_code = v_service_code
         AND tier_record.is_active = true
     ) THEN
    RAISE EXCEPTION
      'SwiftPress file analysis has no active coverage-tier configuration'
      USING ERRCODE = '55000';
  END IF;

  IF v_status = 'queued'::public.analysis_status THEN
    UPDATE public.file_analyses AS analysis_record
    SET
      status = 'processing'::public.analysis_status,
      engine_version = v_engine_version,
      started_at = pg_catalog.now()
    WHERE analysis_record.id = p_analysis_id
      AND analysis_record.status =
        'queued'::public.analysis_status;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'SwiftPress file analysis state changed concurrently'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_status = 'processing'::public.analysis_status
        AND v_existing_engine_version = v_engine_version THEN
    NULL;
  ELSIF v_status = 'processing'::public.analysis_status THEN
    RAISE EXCEPTION
      'SwiftPress file analysis is already claimed by a different engine version'
      USING ERRCODE = '55000';
  ELSE
    RAISE EXCEPTION
      'SwiftPress terminal file analysis cannot be claimed'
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
    'coverage_tiers',
      CASE
        WHEN analysis_record.service_code IN (
          'bw_print',
          'colored_print'
        ) THEN COALESCE(
          (
            SELECT pg_catalog.jsonb_agg(
              pg_catalog.jsonb_build_object(
                'coverage_tier_id', tier_record.id,
                'tier_code', tier_record.tier_code,
                'display_name', tier_record.display_name,
                'trigger_type', tier_record.trigger_type,
                'minimum_coverage_pct',
                  tier_record.minimum_coverage_pct,
                'maximum_coverage_pct',
                  tier_record.maximum_coverage_pct
              )
              ORDER BY tier_record.sort_order, tier_record.tier_code
            )
            FROM public.coverage_tiers AS tier_record
            WHERE tier_record.service_code =
                analysis_record.service_code
              AND tier_record.is_active = true
          ),
          '[]'::jsonb
        )
        ELSE NULL
      END
  )
  INTO v_context
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = p_analysis_id;

  RETURN v_context;
END;
$function$;

COMMENT ON FUNCTION
  public.claim_registered_customer_file_analysis(uuid, text) IS
  'Claims one eligible queued AFA row and returns only the trusted processing context, including active coverage tiers when required.';

-- ------------------------------------------------------------
-- COMPLETE PROCESSING ANALYSIS
-- ------------------------------------------------------------

CREATE FUNCTION public.complete_registered_customer_file_analysis(
  p_analysis_id uuid,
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
DECLARE
  v_service_code text;
  v_trusted_page_count integer;
  v_result_count bigint;
  v_distinct_page_count bigint;
  v_valid_tier_count bigint;
  v_inserted_page_count bigint;
BEGIN
  IF p_analysis_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress analysis identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_total_pages IS NULL OR p_total_pages <= 0 THEN
    RAISE EXCEPTION
      'SwiftPress completed analysis requires a positive total page count'
      USING ERRCODE = '22023';
  END IF;

  IF p_summary IS NULL
     OR pg_catalog.jsonb_typeof(p_summary) <> 'object' THEN
    RAISE EXCEPTION
      'SwiftPress completed analysis summary must be a JSON object'
      USING ERRCODE = '22023';
  END IF;

  IF p_page_results IS NULL
     OR pg_catalog.jsonb_typeof(p_page_results) <> 'array' THEN
    RAISE EXCEPTION
      'SwiftPress page results must be a JSON array'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:file-analysis:analysis:' || p_analysis_id::text,
      0
    )
  );

  SELECT
    analysis_record.service_code,
    file_record.page_count
  INTO
    v_service_code,
    v_trusted_page_count
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.status =
      'processing'::public.analysis_status
    AND analysis_record.engine_version IS NOT NULL
    AND pg_catalog.btrim(analysis_record.engine_version) <> ''
    AND analysis_record.service_code = submission_record.service_code
    AND analysis_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND service_record.requires_afa = true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope =
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status =
      'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress file analysis is not eligible for completion'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_total_pages <> v_trusted_page_count THEN
    RAISE EXCEPTION
      'SwiftPress analysis total pages do not match the trusted validated page count'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.file_page_analyses AS page_record
    WHERE page_record.file_analysis_id = p_analysis_id
  ) THEN
    RAISE EXCEPTION
      'SwiftPress processing analysis already has persisted page results'
      USING ERRCODE = '55000';
  END IF;

  IF v_service_code = 'book_binding' THEN
    IF pg_catalog.jsonb_array_length(p_page_results) <> 0 THEN
      RAISE EXCEPTION
        'SwiftPress Book Binding analysis cannot contain page classifications'
        USING ERRCODE = '22023';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements(p_page_results)
        AS result_record(value)
      WHERE pg_catalog.jsonb_typeof(result_record.value) <> 'object'
        OR result_record.value ? 'tier_code_snapshot'
        OR result_record.value ? 'tier_name_snapshot'
    ) THEN
      RAISE EXCEPTION
        'SwiftPress page results must be objects and cannot supply trusted tier snapshots'
        USING ERRCODE = '22023';
    END IF;

    SELECT
      pg_catalog.count(*),
      pg_catalog.count(DISTINCT parsed_result.page_number)
    INTO
      v_result_count,
      v_distinct_page_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results)
      AS parsed_result(
        page_number integer,
        coverage_tier_id uuid,
        has_graphic boolean,
        black_coverage_pct numeric(5,2),
        colored_coverage_pct numeric(5,2),
        analysis_payload jsonb
      );

    IF v_result_count <> p_total_pages
       OR v_distinct_page_count <> p_total_pages
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_to_recordset(p_page_results)
           AS parsed_result(page_number integer)
         WHERE parsed_result.page_number IS NULL
           OR parsed_result.page_number < 1
           OR parsed_result.page_number > p_total_pages
       ) THEN
      RAISE EXCEPTION
        'SwiftPress page results must contain exactly pages 1 through the trusted page count once each'
        USING ERRCODE = '22023';
    END IF;

    SELECT pg_catalog.count(*)
    INTO v_valid_tier_count
    FROM pg_catalog.jsonb_to_recordset(p_page_results)
      AS parsed_result(
        page_number integer,
        coverage_tier_id uuid
      )
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = parsed_result.coverage_tier_id
     AND tier_record.service_code = v_service_code
     AND tier_record.is_active = true;

    IF v_valid_tier_count <> p_total_pages THEN
      RAISE EXCEPTION
        'SwiftPress every page result requires an active coverage tier for the analysis service'
        USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.file_page_analyses (
      file_analysis_id,
      page_number,
      coverage_tier_id,
      tier_code_snapshot,
      tier_name_snapshot,
      has_graphic,
      black_coverage_pct,
      colored_coverage_pct,
      analysis_payload
    )
    SELECT
      p_analysis_id,
      parsed_result.page_number,
      tier_record.id,
      tier_record.tier_code,
      tier_record.display_name,
      COALESCE(parsed_result.has_graphic, false),
      parsed_result.black_coverage_pct,
      parsed_result.colored_coverage_pct,
      COALESCE(parsed_result.analysis_payload, '{}'::jsonb)
    FROM pg_catalog.jsonb_to_recordset(p_page_results)
      AS parsed_result(
        page_number integer,
        coverage_tier_id uuid,
        has_graphic boolean,
        black_coverage_pct numeric(5,2),
        colored_coverage_pct numeric(5,2),
        analysis_payload jsonb
      )
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = parsed_result.coverage_tier_id
     AND tier_record.service_code = v_service_code
     AND tier_record.is_active = true
    ORDER BY parsed_result.page_number;

    GET DIAGNOSTICS v_inserted_page_count = ROW_COUNT;

    IF v_inserted_page_count <> p_total_pages THEN
      RAISE EXCEPTION
        'SwiftPress active coverage-tier configuration changed during page-result persistence'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  UPDATE public.file_analyses AS analysis_record
  SET
    status = 'completed'::public.analysis_status,
    total_pages = p_total_pages,
    summary = p_summary,
    error_code = NULL,
    error_message = NULL,
    completed_at = pg_catalog.now()
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.status =
      'processing'::public.analysis_status;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress file analysis state changed concurrently'
      USING ERRCODE = '55000';
  END IF;

  RETURN p_analysis_id;
END;
$function$;

COMMENT ON FUNCTION
  public.complete_registered_customer_file_analysis(uuid, integer, jsonb, jsonb) IS
  'Atomically records trusted AFA page output when required and completes one eligible processing analysis without calculating money.';

-- ------------------------------------------------------------
-- FAIL PROCESSING ANALYSIS
-- ------------------------------------------------------------

CREATE FUNCTION public.fail_registered_customer_file_analysis(
  p_analysis_id uuid,
  p_error_code text,
  p_error_message text
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_error_code text := NULLIF(pg_catalog.btrim(p_error_code), '');
  v_error_message text := NULLIF(pg_catalog.btrim(p_error_message), '');
BEGIN
  IF p_analysis_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress analysis identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF v_error_code IS NULL AND v_error_message IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress failed analysis requires a safe nonblank error field'
      USING ERRCODE = '22023';
  END IF;

  IF pg_catalog.length(COALESCE(v_error_code, '')) > 128
     OR pg_catalog.length(COALESCE(v_error_message, '')) > 2000
     OR COALESCE(v_error_code, '') ~ '[[:cntrl:]]'
     OR COALESCE(v_error_message, '') ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION
      'SwiftPress analysis failure information is not safe to persist'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:file-analysis:analysis:' || p_analysis_id::text,
      0
    )
  );

  UPDATE public.file_analyses AS analysis_record
  SET
    status = 'failed'::public.analysis_status,
    total_pages = NULL,
    summary = '{}'::jsonb,
    error_code = v_error_code,
    error_message = v_error_message,
    completed_at = pg_catalog.now()
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.status =
      'processing'::public.analysis_status
    AND analysis_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.file_page_analyses AS page_record
      WHERE page_record.file_analysis_id = analysis_record.id
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress file analysis is not an unclassified processing analysis'
      USING ERRCODE = '55000';
  END IF;

  RETURN p_analysis_id;
END;
$function$;

COMMENT ON FUNCTION
  public.fail_registered_customer_file_analysis(uuid, text, text) IS
  'Records safe failure information for one processing AFA row without page classifications or pricing effects.';

-- ------------------------------------------------------------
-- EXECUTION AND OWNERSHIP BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION public.queue_registered_customer_file_analysis(uuid)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.claim_registered_customer_file_analysis(uuid, text)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.complete_registered_customer_file_analysis(
  uuid,
  integer,
  jsonb,
  jsonb
)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.fail_registered_customer_file_analysis(
  uuid,
  text,
  text
)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.queue_registered_customer_file_analysis(uuid)
TO service_role;

GRANT EXECUTE
ON FUNCTION public.claim_registered_customer_file_analysis(uuid, text)
TO service_role;

GRANT EXECUTE
ON FUNCTION public.complete_registered_customer_file_analysis(
  uuid,
  integer,
  jsonb,
  jsonb
)
TO service_role;

GRANT EXECUTE
ON FUNCTION public.fail_registered_customer_file_analysis(
  uuid,
  text,
  text
)
TO service_role;

GRANT CREATE
ON SCHEMA public
TO swiftpress_file_analysis_owner;

GRANT swiftpress_file_analysis_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.queue_registered_customer_file_analysis(uuid)
OWNER TO swiftpress_file_analysis_owner;

ALTER FUNCTION public.claim_registered_customer_file_analysis(uuid, text)
OWNER TO swiftpress_file_analysis_owner;

ALTER FUNCTION public.complete_registered_customer_file_analysis(
  uuid,
  integer,
  jsonb,
  jsonb
)
OWNER TO swiftpress_file_analysis_owner;

ALTER FUNCTION public.fail_registered_customer_file_analysis(
  uuid,
  text,
  text
)
OWNER TO swiftpress_file_analysis_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_file_analysis_owner;

REVOKE swiftpress_file_analysis_owner
FROM postgres;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_file_analysis_owner'::regrole
      OR membership_record.member =
        'swiftpress_file_analysis_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_file_analysis_owner retains unsafe role membership';
  END IF;
END;
$$;

COMMIT;
