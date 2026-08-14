BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected Registered-Customer AFA result read.
--
-- This migration exposes one minimized authenticated projection
-- for the caller-owned mutable Registered-Customer order setup.
-- It reads persisted AFA output only and performs no lifecycle,
-- pricing, order, payment, queue, or estimate mutation.
-- ============================================================

-- ------------------------------------------------------------
-- LEAST-PRIVILEGE AFA READ DEPENDENCIES
-- ------------------------------------------------------------

GRANT SELECT (
  id,
  file_id,
  service_code,
  status,
  total_pages
)
ON TABLE public.file_analyses
TO swiftpress_function_owner;

GRANT SELECT (
  file_analysis_id,
  page_number,
  tier_code_snapshot,
  tier_name_snapshot,
  has_graphic,
  black_coverage_pct,
  colored_coverage_pct
)
ON TABLE public.file_page_analyses
TO swiftpress_function_owner;

-- ------------------------------------------------------------
-- CALLER-OWNED MUTABLE-SETUP AFA READ POLICIES
-- ------------------------------------------------------------

CREATE POLICY file_analyses_protected_owner_select_registered_setup
ON public.file_analyses
FOR SELECT
TO swiftpress_function_owner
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
  )
);

CREATE POLICY file_page_analyses_protected_owner_select_registered_setup
ON public.file_page_analyses
FOR SELECT
TO swiftpress_function_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    WHERE analysis_record.id =
      file_page_analyses.file_analysis_id
      AND EXISTS (
        SELECT 1
        FROM public.order_files AS file_record
        WHERE file_record.id = analysis_record.file_id
      )
  )
);

-- ------------------------------------------------------------
-- PROTECTED CUSTOMER RESULT PROJECTION
-- ------------------------------------------------------------

CREATE FUNCTION public.get_registered_customer_file_analysis_results(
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
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress AFA result read requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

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
  WHERE submission_record.id = p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer AFA results are unavailable'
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
      'SwiftPress Registered-Customer AFA results are unavailable'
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

COMMENT ON FUNCTION
  public.get_registered_customer_file_analysis_results(uuid) IS
  'Returns the minimized persisted AFA file and page results for one caller-owned mutable Registered-Customer order setup.';

-- ------------------------------------------------------------
-- EXECUTION AND OWNERSHIP BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION public.get_registered_customer_file_analysis_results(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.get_registered_customer_file_analysis_results(uuid)
TO authenticated;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.get_registered_customer_file_analysis_results(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;
